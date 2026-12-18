import Foundation
import CryptoKit

// MARK: - What a table's QR code carries

/// One table's results, small enough for a QR code: compact JSON, compressed, then base64.
/// Only phones with the full version can make one, so it carries a flag, and a phone
/// that reads one without the flag turns it down.
nonisolated struct TablePayload: Codable, Equatable, Sendable {
    /// The only format so far.
    static let currentVersion = 1

    struct Entry: Codable, Equatable, Sendable {
        /// Player id.
        var i: UUID
        /// Name.
        var n: String
        /// Balance for the session, in cents.
        var b: Int
        /// Wins.
        var w: Int
    }

    /// Format version.
    var v: Int
    /// Session id.
    var s: UUID
    /// Table id.
    var t: UUID
    /// When the table ended (seconds since 1970).
    var e: Int
    /// Players, with their balances.
    var p: [Entry]
    /// Hands played.
    var h: Int
    /// Made by a phone with the full version.
    var f: Bool?
    /// Checksum of everything above.
    var c: String

    var players: [Player] { p.map { Player(id: $0.i, name: $0.n) } }
    var endedAt: Date { Date(timeIntervalSince1970: TimeInterval(e)) }
}

nonisolated enum TableShareError: Error, Equatable, Sendable {
    /// Not something this app made.
    case notACode
    case checksumFailed
    case unsupportedVersion
    /// Made by a phone without the full version.
    case notFullVersion
}

nonisolated enum TableShare {
    /// Four tables at most: the phone settling up, and three more.
    static let maxTables = 4

    // MARK: Making a code

    /// What `session`'s own line-ups came to (tables scanned in from elsewhere are not included).
    static func payload(for session: Session, tableID: UUID, endedAt: Date) -> TablePayload {
        var totals = SessionTotals()
        for lineUp in session.lineUps {
            let game = lineUp.game
            totals.add(players: lineUp.players, balances: game.balances, wins: Session.wins(in: game))
        }
        var payload = TablePayload(
            v: TablePayload.currentVersion, s: session.id, t: tableID,
            e: Int(endedAt.timeIntervalSince1970),
            p: totals.players.indices.map {
                .init(i: totals.players[$0].id, n: totals.players[$0].name,
                      b: totals.balances[$0], w: totals.wins[$0])
            },
            h: session.handsPlayed, f: true, c: "")
        payload.c = checksum(of: payload)
        return payload
    }

    /// Compact JSON, compressed, base64: the text that goes in the QR code.
    static func encode(_ payload: TablePayload) -> String? {
        guard let json = try? encoder.encode(payload),
              let packed = try? (json as NSData).compressed(using: .zlib) else { return nil }
        return (packed as Data).base64EncodedString()
    }

    // MARK: Reading a code

    static func decode(_ text: String) throws -> TablePayload {
        guard let packed = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let json = try? (packed as NSData).decompressed(using: .zlib),
              let payload = try? JSONDecoder().decode(TablePayload.self, from: json as Data) else {
            throw TableShareError.notACode
        }
        guard payload.c == checksum(of: payload) else { throw TableShareError.checksumFailed }
        guard payload.v == TablePayload.currentVersion else { throw TableShareError.unsupportedVersion }
        guard payload.f == true else { throw TableShareError.notFullVersion }
        return payload
    }

    // MARK: Checksum

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    /// The first eight bytes of a SHA-256 over the payload with its checksum left blank.
    static func checksum(of payload: TablePayload) -> String {
        var blank = payload
        blank.c = ""
        let data = (try? encoder.encode(blank)) ?? Data()
        return SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Matching players

    /// Where each of a table's players stands against the people already on this phone.
    struct Matching: Equatable, Sendable {
        /// Scanned player id to the id on this phone, for those that matched (id, then name).
        var resolved: [UUID: Player]
        /// Players that need the user to say who they are.
        var unresolved: [TablePayload.Entry]
    }

    /// Matches by id, then by name (ignoring case and spaces). A name shared by two people on this
    /// phone can't be matched safely, so it is left for the user.
    static func match(_ payload: TablePayload, against local: [Player]) -> Matching {
        var resolved: [UUID: Player] = [:]
        var unresolved: [TablePayload.Entry] = []
        var taken: Set<UUID> = []
        for entry in payload.p {
            if let byID = local.first(where: { $0.id == entry.i }) {
                resolved[entry.i] = byID
                taken.insert(byID.id)
            }
        }
        for entry in payload.p where resolved[entry.i] == nil {
            let named = local.filter { key($0.name) == key(entry.n) && !taken.contains($0.id) }
            if named.count == 1, let only = named.first {
                resolved[entry.i] = only
                taken.insert(only.id)
            } else {
                unresolved.append(entry)
            }
        }
        return Matching(resolved: resolved, unresolved: unresolved)
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The table's results, written in terms of this phone's players. `choices` says who each
    /// unmatched player is (`nil`, or absent, is a new player who keeps their own id).
    static func result(from payload: TablePayload, matching: Matching,
                       choices: [UUID: Player?]) -> TableResult {
        var players: [Player] = []
        var balances: [Int] = []
        var wins: [Int] = []
        for entry in payload.p {
            let player: Player
            if let match = matching.resolved[entry.i] {
                player = match
            } else if let chosen = choices[entry.i], let chosen {
                player = chosen
            } else {
                player = Player(id: entry.i, name: entry.n)
            }
            players.append(player)
            balances.append(entry.b)
            wins.append(entry.w)
        }
        return TableResult(id: payload.t, endedAt: payload.endedAt, players: players,
                           balances: balances, wins: wins, handCount: payload.h)
    }
}

// MARK: - Adding tables to a session

extension Session {
    /// This phone's own table plus those scanned in, up to four.
    var canAddTable: Bool { tableCount < TableShare.maxTables }

    /// Has this table been scanned in already?
    func hasTable(_ id: UUID) -> Bool { (addedTables ?? []).contains { $0.id == id } }

    /// Each table as (number, players, hands): this phone is table 1.
    var tableSummaries: [(number: Int, names: [String], hands: Int)] {
        var rows = [(number: 1, names: totalsOfOwnLineUps.players.map(\.name), hands: handsPlayed)]
        for (index, table) in (addedTables ?? []).enumerated() {
            rows.append((index + 2, table.players.map(\.name), table.handCount))
        }
        return rows
    }

    private var totalsOfOwnLineUps: SessionTotals {
        var totals = SessionTotals()
        for lineUp in lineUps {
            totals.add(players: lineUp.players, balances: lineUp.game.balances, wins: Session.wins(in: lineUp.game))
        }
        return totals
    }
}

nonisolated enum AddTableOutcome: Equatable, Sendable {
    case added
    /// This table was scanned before, so nothing changed.
    case alreadyAdded
    /// From a different session, or this phone's own table.
    case wrongSession
    case tooManyTables
}

extension GameStore {
    /// The code for this phone's table. The table id is made once and kept, so showing it again
    /// gives the same code.
    func ownTablePayload() -> TablePayload? {
        guard let index = sessionIndex else { return nil }
        let session = library.sessions[index]
        let id = session.id
        return TableShare.payload(for: session, tableID: id, endedAt: session.endedAt ?? now())
    }

    /// Work out who a scanned table's players are on this phone.
    func matching(for payload: TablePayload) -> TableShare.Matching {
        let local = session.map { crewAndSessionPlayers(in: $0) } ?? []
        return TableShare.match(payload, against: local)
    }

    /// Everyone this phone knows: the session's players and the crew.
    func crewAndSessionPlayers(in session: Session) -> [Player] {
        var seen = Set<UUID>()
        var all: [Player] = []
        for player in session.totals.players + crew.map({ Player(id: $0.id, name: $0.name) }) where seen.insert(player.id).inserted {
            all.append(player)
        }
        return all
    }

    /// Adds a scanned table to the running session.
    @discardableResult
    func addTable(_ payload: TablePayload, choices: [UUID: Player?] = [:]) -> AddTableOutcome {
        guard let index = sessionIndex else { return .wrongSession }
        var session = library.sessions[index]
        if session.hasTable(payload.t) || payload.t == (session.id) { return .alreadyAdded }
        guard session.canAddTable else { return .tooManyTables }
        let result = TableShare.result(from: payload, matching: matching(for: payload), choices: choices)
        session.addedTables = (session.addedTables ?? []) + [result]
        library.sessions[index] = session
        commitLibrary()
        return .added
    }

    /// The tables already scanned in, newest last.
    var addedTables: [TableResult] { session?.addedTables ?? [] }
}
