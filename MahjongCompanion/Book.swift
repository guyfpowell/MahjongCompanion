import Foundation
import UniformTypeIdentifiers

// MARK: - The book

/// Everything a second paid phone needs to track a session and hand the book back: the crew,
/// every finished session, which payments are ticked, and the house rules. A session still
/// being played is not in it. One small file, so it can be sent by text.
nonisolated struct Book: Codable, Equatable, Sendable {
    static let currentFormat = 1

    var format: Int
    var sentAt: Date
    /// Who sent it, if they have said.
    var sender: String?
    var sessions: [Session]
    var crew: [CrewMember]
    var paidPayments: [String]
    var houseRules: GameSettings?
    var houseRulesChangedAt: Date?

    init(format: Int, sentAt: Date, sender: String?, sessions: [Session], crew: [CrewMember],
         paidPayments: [String], houseRules: GameSettings?, houseRulesChangedAt: Date?) {
        self.format = format
        self.sentAt = sentAt
        self.sender = sender
        self.sessions = sessions
        self.crew = crew
        self.paidPayments = paidPayments
        self.houseRules = houseRules
        self.houseRulesChangedAt = houseRulesChangedAt
    }

    /// Wraps up `library`. Sessions still running stay behind.
    init(from library: Library, at date: Date) {
        format = Self.currentFormat
        sentAt = date
        sender = library.ownerName
        sessions = library.sessions.filter { !$0.isRunning && $0.handsPlayed > 0 }
        crew = library.crew ?? []
        paidPayments = library.paidPayments ?? []
        houseRules = library.houseRules
        houseRulesChangedAt = library.houseRulesChangedAt
    }
}

nonisolated enum BookError: Error, Equatable, Sendable {
    case notABook
    /// Made by a newer version of the app.
    case newerFormat
}

nonisolated extension Book {
    /// The file's own type: `.mahjtally`, UTF-8 JSON, `application/json`. See `BookFile`.
    static let fileExtension = "mahjtally"
    /// The extension of the first, TestFlight-only format. Still opened.
    static let legacyFileExtension = "mahjongbook"

    /// Whether a file name is one of ours.
    static func isBookFile(_ url: URL) -> Bool {
        [fileExtension, legacyFileExtension].contains(url.pathExtension.lowercased())
    }

    /// The platform-neutral JSON file (docs/pass-on-the-scores-format.md).
    func fileData() throws -> Data { try BookFile.encode(self) }

    /// Reads the current JSON format, or the first format (zlib-compressed JSON in the app's own
    /// layout) that TestFlight testers may still have.
    static func read(_ data: Data) throws -> Book {
        if let first = data.first(where: { !" \n\r\t".utf8.contains($0) }), first == UInt8(ascii: "{") {
            return try BookFile.decode(data)
        }
        return try readFirstFormat(data)
    }

    private static func readFirstFormat(_ data: Data) throws -> Book {
        guard let json = try? (data as NSData).decompressed(using: .zlib) as Data,
              let book = try? Library.makeDecoder().decode(Book.self, from: json) else { throw BookError.notABook }
        guard book.format <= currentFormat else { throw BookError.newerFormat }
        return book
    }

    /// "Mahjong scores 18 Dec.mahjtally"
    var fileName: String {
        "Mahjong scores \(sentAt.formatted(.dateTime.day().month(.abbreviated))).\(Self.fileExtension)"
    }
}

extension UTType {
    /// Declared in the app's Info.plist (see Config/Info-Extra.plist).
    static let mahjongBook = UTType(exportedAs: "com.mahjtally.book", conformingTo: .data)
}

// MARK: - What opening a book would change

nonisolated struct BookSummary: Equatable, Sendable {
    var newSessions = 0
    /// Sessions both phones have, where the book's copy is newer.
    var updatedSessions = 0
    var newPlayers: [String] = []
    var renamedPlayers = 0
    /// Payments ticked in the book that aren't ticked here.
    var newlyPaid = 0
    var rulesUpdated = false
    /// What is still owed once the book is in.
    var owedTotal = 0
    var owedCount = 0

    var isEmpty: Bool {
        newSessions == 0 && updatedSessions == 0 && newPlayers.isEmpty
            && renamedPlayers == 0 && newlyPaid == 0 && !rulesUpdated
    }
}

nonisolated extension Library {
    /// Adds what is new in `book`. Nothing here is ever removed:
    /// - sessions, players and payments are matched by id; new ones are added;
    /// - a session on both phones keeps its most recently changed copy (a tie keeps this phone's);
    /// - a payment ticked on either phone stays ticked;
    /// - a renamed player, and the house rules, keep whichever change is most recent;
    /// - a session being played on this phone is left alone.
    func merged(with book: Book) -> (library: Library, summary: BookSummary) {
        var library = self
        var summary = BookSummary()

        for incoming in book.sessions where !incoming.isRunning {
            if let at = library.sessions.firstIndex(where: { $0.id == incoming.id }) {
                let mine = library.sessions[at]
                if mine.isRunning { continue }
                if incoming.lastChanged > mine.lastChanged {
                    library.sessions[at] = incoming
                    summary.updatedSessions += 1
                }
            } else {
                library.sessions.append(incoming)
                summary.newSessions += 1
            }
        }
        if summary.newSessions > 0 {
            // Keep them in the order they were started. Ties keep their order.
            library.sessions = library.sessions.enumerated()
                .sorted { ($0.element.startedAt, $0.offset) < ($1.element.startedAt, $1.offset) }
                .map(\.element)
        }

        var crew = library.crew ?? []
        for incoming in book.crew {
            if let at = crew.firstIndex(where: { $0.id == incoming.id }) {
                let mine = crew[at]
                let theirs = incoming.modifiedAt ?? .distantPast
                if theirs > (mine.modifiedAt ?? .distantPast), incoming.name != mine.name || incoming.archived != mine.archived {
                    if incoming.name != mine.name { summary.renamedPlayers += 1 }
                    crew[at].name = incoming.name
                    crew[at].archived = incoming.archived
                    crew[at].modifiedAt = incoming.modifiedAt
                }
            } else {
                crew.append(incoming)
                summary.newPlayers.append(incoming.name)
            }
        }
        if !crew.isEmpty || library.crew != nil { library.crew = crew }

        let have = Set(library.paidPayments ?? [])
        let added = Set(book.paidPayments).subtracting(have)
        summary.newlyPaid = added.count
        if !added.isEmpty { library.paidPayments = have.union(added).sorted() }

        if let rules = book.houseRules, rules != library.houseRules {
            let theirs = book.houseRulesChangedAt ?? .distantPast
            if library.houseRules == nil || theirs > (library.houseRulesChangedAt ?? .distantPast) {
                library.houseRules = rules
                library.houseRulesChangedAt = book.houseRulesChangedAt
                summary.rulesUpdated = true
            }
        }

        let owed = library.owed
        summary.owedTotal = owed.total
        summary.owedCount = owed.count
        return (library, summary)
    }

    /// Unticked payments from ended sessions, and what they come to.
    var owed: (total: Int, count: Int) {
        let paid = Set(paidPayments ?? [])
        let unpaid = sessions
            .filter { !$0.isRunning && $0.handsPlayed > 0 }
            .flatMap { $0.paymentRecords(paid: paid) }
            .filter { !$0.paid }
        return (unpaid.reduce(0) { $0 + $1.amount }, unpaid.count)
    }
}

// MARK: - Sending and receiving

extension GameStore {
    /// The book for sending, or nil on a phone without the full version.
    func makeBook() -> Book { Book(from: library, at: now()) }

    /// What opening `book` would change here.
    func summary(of book: Book) -> BookSummary { library.merged(with: book).summary }

    /// Adds what is new in `book`. Returns what changed.
    @discardableResult
    func receive(_ book: Book) -> BookSummary {
        let (merged, summary) = library.merged(with: book)
        guard !summary.isEmpty else { return summary }
        let running = library.currentSessionID
        library = merged
        library.currentSessionID = running
        // A phone waiting at Home or Take your seats picks up the new rules.
        if !hasRunningSession { load(Self.template(from: library)) }
        commitLibrary()
        return summary
    }

    /// The sessions, crew and money the book holds, for the Send the book screen.
    var bookCounts: (sessions: Int, crew: Int, owedTotal: Int, owedCount: Int, pie: Int?) {
        let book = makeBook()
        let owed = library.owed
        let rules = library.houseRules ?? GameSettings()
        return (book.sessions.count, book.crew.count, owed.total, owed.count, rules.lossLimit)
    }

    func setOwnerName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        library.ownerName = trimmed.isEmpty ? nil : trimmed
        commitLibrary()
    }
}
