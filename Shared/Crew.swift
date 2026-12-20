import Foundation

// MARK: - Crew

/// A saved player (full version). Archiving hides someone without touching their history.
nonisolated struct CrewMember: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var archived: Bool
    var addedAt: Date
    /// When the name or archived flag last changed.
    var modifiedAt: Date?

    init(id: UUID = UUID(), name: String, archived: Bool = false, addedAt: Date) {
        self.id = id
        self.name = name
        self.archived = archived
        self.addedAt = addedAt
    }

    var player: Player { Player(id: id, name: name) }
}

/// How a crew member has played: when they last sat down, and in how many sessions.
nonisolated struct CrewActivity: Equatable, Sendable {
    var lastPlayed: Date?
    var sessions: Int
}

// MARK: - Standings

nonisolated struct StandingRow: Equatable, Identifiable, Sendable {
    var id: UUID
    var name: String
    /// Net total across every session in range, in cents.
    var net: Int
    var wins: Int
}

nonisolated enum StandingsRange: Hashable, Sendable {
    case year(Int)
    case allTime
}

nonisolated enum Standings {
    /// Net total and wins for everyone who played, best first (name breaks ties).
    /// Players are matched by id; one that isn't in the crew but shares a crew member's name
    /// (someone from a free session) counts as that crew member.
    static func compute(sessions: [Session], crew: [CrewMember], range: StandingsRange,
                        calendar: Calendar = .current) -> [StandingRow] {
        var rows: [UUID: StandingRow] = [:]
        var order: [UUID] = []
        let byName = Dictionary(crew.map { ($0.name.lowercased(), $0.id) }, uniquingKeysWith: { first, _ in first })
        let crewIDs = Set(crew.map(\.id))
        let names = Dictionary(uniqueKeysWithValues: crew.map { ($0.id, $0.name) })

        for session in sessions where session.handsPlayed > 0 {
            if case .year(let year) = range, calendar.component(.year, from: date(of: session)) != year { continue }
            let totals = session.totals
            for (index, player) in totals.players.enumerated() {
                var id = player.id
                if !crewIDs.contains(id), let match = byName[player.name.lowercased()] { id = match }
                if rows[id] == nil {
                    rows[id] = StandingRow(id: id, name: names[id] ?? player.name, net: 0, wins: 0)
                    order.append(id)
                }
                rows[id]!.net += totals.balances[index]
                rows[id]!.wins += totals.wins[index]
            }
        }
        return order.compactMap { rows[$0] }
            .sorted { ($0.net, $1.name) > ($1.net, $0.name) }
    }

    /// The day a session counts for: its first hand, or when it started.
    static func date(of session: Session) -> Date { session.firstHandAt ?? session.startedAt }

    /// The years that have sessions in them, newest first.
    static func years(in sessions: [Session], calendar: Calendar = .current) -> [Int] {
        Set(sessions.filter { $0.handsPlayed > 0 }
            .map { calendar.component(.year, from: date(of: $0)) }).sorted(by: >)
    }
}
