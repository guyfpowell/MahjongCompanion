import Foundation

// MARK: - Crew operations on the store

extension GameStore {
    /// Everyone not archived, most recently played first. Newly added people come before those who
    /// have never played.
    var crew: [CrewMember] {
        let activity = crewActivity
        return (library.crew ?? []).filter { !$0.archived }.sorted { a, b in
            let da = activity[a.id]?.lastPlayed ?? a.addedAt
            let db = activity[b.id]?.lastPlayed ?? b.addedAt
            return da != db ? da > db : a.name < b.name
        }
    }

    var archivedCrew: [CrewMember] {
        (library.crew ?? []).filter(\.archived).sorted { $0.name < $1.name }
    }

    /// When each crew member last played and how many sessions they have been in.
    var crewActivity: [UUID: CrewActivity] {
        var result: [UUID: CrewActivity] = [:]
        let crew = library.crew ?? []
        let byName = Dictionary(crew.map { ($0.name.lowercased(), $0.id) }, uniquingKeysWith: { first, _ in first })
        let ids = Set(crew.map(\.id))
        for session in library.sessions where session.handsPlayed > 0 {
            let when = Standings.date(of: session)
            var seen: Set<UUID> = []
            for lineUp in session.lineUps where lineUp.handsPlayed > 0 {
                for player in lineUp.players {
                    let id = ids.contains(player.id) ? player.id : (byName[player.name.lowercased()] ?? player.id)
                    guard ids.contains(id), seen.insert(id).inserted else { continue }
                    var entry = result[id] ?? CrewActivity(lastPlayed: nil, sessions: 0)
                    entry.sessions += 1
                    if entry.lastPlayed.map({ when > $0 }) ?? true { entry.lastPlayed = when }
                    result[id] = entry
                }
            }
        }
        return result
    }

    /// Adds someone to the crew. A name already in the crew (even archived) returns that person.
    @discardableResult
    func addCrewMember(name: String) -> CrewMember? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var crew = library.crew ?? []
        if let at = crew.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            crew[at].archived = false
            library.crew = crew
            commitLibrary()
            return crew[at]
        }
        let member = CrewMember(name: trimmed, addedAt: now())
        crew.append(member)
        library.crew = crew
        commitLibrary()
        return member
    }

    func renameCrewMember(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var crew = library.crew, let at = crew.firstIndex(where: { $0.id == id }) else { return }
        crew[at].name = trimmed
        crew[at].modifiedAt = now()
        library.crew = crew
        commitLibrary()
    }

    func setArchived(_ archived: Bool, for id: UUID) {
        guard var crew = library.crew, let at = crew.firstIndex(where: { $0.id == id }) else { return }
        crew[at].archived = archived
        crew[at].modifiedAt = now()
        library.crew = crew
        commitLibrary()
    }

    /// Crew members for the people already at this table (Change players), adding to the crew
    /// anyone who isn't in it yet, such as people from a session played before the upgrade.
    func crewMembers(for players: [Player]) -> [CrewMember] {
        var result: [CrewMember] = []
        var crew = library.crew ?? []
        for player in players where !player.name.trimmingCharacters(in: .whitespaces).isEmpty {
            if let existing = crew.first(where: { $0.id == player.id })
                ?? crew.first(where: { $0.name.caseInsensitiveCompare(player.name) == .orderedSame }) {
                if existing.archived, let at = crew.firstIndex(where: { $0.id == existing.id }) {
                    crew[at].archived = false
                }
                result.append(crew.first { $0.id == existing.id }!)
            } else {
                let member = CrewMember(id: player.id, name: player.name, addedAt: now())
                crew.append(member)
                result.append(member)
            }
        }
        if crew != (library.crew ?? []) {
            library.crew = crew
            commitLibrary()
        }
        return result
    }

    /// Standings from every session saved, this year or all time.
    func standings(for range: StandingsRange) -> [StandingRow] {
        Standings.compute(sessions: library.sessions, crew: library.crew ?? [], range: range)
    }
}
