import Foundation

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
