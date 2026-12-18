import Foundation
import Testing
@testable import MahjongCompanion

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

@MainActor
@Suite("Crew")
struct CrewTests {
    private func make() -> (GameStore, URL, TestClock) {
        let clock = TestClock()
        let url = tempLibraryURL()
        return (GameStore(fileURL: url, now: { clock.date }), url, clock)
    }

    /// Plays one session with these crew members and ends it. `winner` is a seat.
    private func playSession(_ store: GameStore, _ clock: TestClock, _ members: [CrewMember],
                             winner: Int, value: Int = 25) {
        store.startSession()
        store.startPlaying(names: members.map(\.name), settings: GameSettings(), players: members.map(\.player))
        store.record(.win(winner: winner, source: .selfPick, value: value, jokers: .withJokers))
        store.endSession()
    }

    @Test func addRenameAndArchive() throws {
        let (store, url, _) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let linda = try #require(store.addCrewMember(name: "  Linda "))
        #expect(linda.name == "Linda")
        #expect(store.addCrewMember(name: "   ") == nil)

        store.renameCrewMember(linda.id, to: "Lindy")
        #expect(store.crew.map(\.name) == ["Lindy"])

        store.setArchived(true, for: linda.id)
        #expect(store.crew.isEmpty)
        #expect(store.archivedCrew.map(\.name) == ["Lindy"])
        store.setArchived(false, for: linda.id)
        #expect(store.crew.map(\.name) == ["Lindy"])
    }

    @Test func thereIsNoLimitOnNumbers() {
        let (store, url, _) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        for index in 0..<60 { store.addCrewMember(name: "Player \(index)") }
        #expect(store.crew.count == 60)
    }

    @Test func addingANameAgainDoesNotDuplicateAndRestoresAnArchivedOne() throws {
        let (store, url, _) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let joan = try #require(store.addCrewMember(name: "Joan"))
        #expect(store.addCrewMember(name: "joan")?.id == joan.id)
        store.setArchived(true, for: joan.id)
        #expect(store.addCrewMember(name: "JOAN")?.id == joan.id)
        #expect(store.crew.count == 1 && store.archivedCrew.isEmpty)
    }

    @Test func archivingKeepsTheirHistory() throws {
        let (store, url, clock) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let members = ["Linda", "Priya", "Joan", "Bev"].compactMap { store.addCrewMember(name: $0) }
        playSession(store, clock, members, winner: 0)
        store.setArchived(true, for: members[3].id)
        #expect(store.library.sessions.count == 1)
        let rows = store.standings(for: .allTime)
        #expect(rows.contains { $0.name == "Bev" })                   // history is untouched
        #expect(!store.crew.contains { $0.name == "Bev" })            // but they're hidden from the crew
    }

    @Test func mostRecentlyPlayedComeFirst() {
        let (store, url, clock) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let all = ["Linda", "Priya", "Joan", "Bev", "Ruth", "Carol"].compactMap { store.addCrewMember(name: $0) }
        clock.advance(hours: 24)
        playSession(store, clock, Array(all[0..<4]), winner: 0)       // Linda Priya Joan Bev
        clock.advance(hours: 24)
        playSession(store, clock, [all[4], all[1], all[2], all[5]], winner: 0)   // Ruth Priya Joan Carol
        // Latest: Ruth, Priya, Joan, Carol (all on the last day); then Linda, Bev the day before.
        let names = store.crew.map(\.name)
        #expect(Set(names.prefix(4)) == ["Ruth", "Priya", "Joan", "Carol"])
        #expect(Set(names.suffix(2)) == ["Linda", "Bev"])
    }

    @Test func activityCountsSessionsAndRemembersTheLastDay() throws {
        let (store, url, clock) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let members = ["Linda", "Priya", "Joan", "Bev"].compactMap { store.addCrewMember(name: $0) }
        playSession(store, clock, members, winner: 0)
        clock.advance(hours: 48)
        playSession(store, clock, members, winner: 1)
        let activity = try #require(store.crewActivity[members[0].id])
        #expect(activity.sessions == 2)
        #expect(activity.lastPlayed == clock.date)
    }

    @Test func seatingFromTheCrewKeepsTheirIdsInTheSession() throws {
        let (store, url, _) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let members = ["Linda", "Priya", "Joan", "Bev"].compactMap { store.addCrewMember(name: $0) }
        store.startPlaying(names: members.map(\.name), settings: GameSettings(), players: members.map(\.player))
        #expect(store.playerIDs == members.map(\.id))
        #expect(store.session?.lineUps[0].players.map(\.id) == members.map(\.id))
    }

    @Test func changePlayersSeatsTheSamePeopleAndAddsAnyoneNotInTheCrew() {
        let (store, url, _) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        // A session started in the free version: Bev isn't in the crew yet, Linda is (under another id).
        let linda = store.addCrewMember(name: "Linda")!
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        let here = zip(store.playerIDs, store.names).map { Player(id: $0, name: $1) }
        let members = store.crewMembers(for: here)
        #expect(members.map(\.name) == GameStore.sampleNames)
        #expect(members[0].id == linda.id)                                  // matched by name
        #expect(store.crew.count == 4)                                      // the rest joined the crew
        #expect(store.crewMembers(for: here).map(\.id) == members.map(\.id)) // and it's stable
    }

    @Test func theCrewIsSaved() throws {
        let (store, url, clock) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let member = try #require(store.addCrewMember(name: "Dot"))
        store.setArchived(true, for: member.id)
        store.addCrewMember(name: "Sandy")
        let again = GameStore(fileURL: url, now: { clock.date })
        #expect(again.crew.map(\.name) == ["Sandy"])
        #expect(again.archivedCrew.map(\.name) == ["Dot"])
    }
}

@MainActor
@Suite("Standings")
struct StandingsTests {
    private func session(_ members: [Player], winner: Int, on date: Date, value: Int = 25,
                         events: [GameEvent]? = nil) -> Session {
        let hands = events ?? [.win(winner: winner, source: .selfPick, value: value, jokers: .withJokers)]
        let lineUp = LineUp(players: members, events: hands, started: true)
        return Session(startedAt: date, firstHandAt: date, endedAt: date.addingTimeInterval(3600), lineUps: [lineUp])
    }

    private let people = ["Linda", "Priya", "Joan", "Bev"].map { Player(name: $0) }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)                     // January 2027
    private var lastYear: Date { now.addingTimeInterval(-200 * 86400) }               // 2026

    @Test func sortedByNetTotalBestFirst() {
        let sessions = [session(people, winner: 1, on: now), session(people, winner: 1, on: now),
                        session(people, winner: 2, on: now)]
        let crew = people.map { CrewMember(id: $0.id, name: $0.name, addedAt: now) }
        let rows = Standings.compute(sessions: sessions, crew: crew, range: .allTime, calendar: utc)
        #expect(rows.first?.name == "Priya")
        #expect(rows.map(\.net) == rows.map(\.net).sorted(by: >))
        #expect(rows.reduce(0) { $0 + $1.net } == 0)
        #expect(rows.first?.wins == 2)
    }

    @Test func thisYearAndAllTimeAreDifferent() {
        let sessions = [session(people, winner: 0, on: lastYear), session(people, winner: 1, on: now)]
        let crew = people.map { CrewMember(id: $0.id, name: $0.name, addedAt: now) }
        let thisYear = Standings.compute(sessions: sessions, crew: crew, range: .year(2027), calendar: utc)
        let allTime = Standings.compute(sessions: sessions, crew: crew, range: .allTime, calendar: utc)
        #expect(thisYear.first?.name == "Priya" && thisYear.first?.wins == 1)
        #expect(allTime.map(\.wins).reduce(0, +) == 2)
        #expect(thisYear.map(\.wins).reduce(0, +) == 1)
        #expect(Standings.years(in: sessions, calendar: utc) == [2027, 2026])
    }

    @Test func aSessionWithNoHandsIsLeftOut() {
        let empty = session(people, winner: 0, on: now, events: [])
        #expect(Standings.compute(sessions: [empty], crew: [], range: .allTime, calendar: utc).isEmpty)
    }

    @Test func aPlayerFromAFreeSessionCountsAsTheCrewMemberWithTheSameName() {
        let free = session(people, winner: 0, on: now)
        let linda = CrewMember(name: "linda", addedAt: now)                  // crew member, different id
        let rows = Standings.compute(sessions: [free], crew: [linda], range: .allTime, calendar: utc)
        #expect(rows.filter { $0.name == "linda" }.count == 1)
        #expect(rows.first { $0.id == linda.id }?.wins == 1)
        #expect(!rows.contains { $0.id == people[0].id })
    }

    @Test func usesTheCrewsCurrentName() {
        let linda = CrewMember(id: people[0].id, name: "Lindy", addedAt: now)
        let rows = Standings.compute(sessions: [session(people, winner: 0, on: now)], crew: [linda],
                                     range: .allTime, calendar: utc)
        #expect(rows.first?.name == "Lindy")
    }

    @Test func combinesLineUpsInOneSession() {
        let other = [people[0], people[1], people[2], Player(name: "Dana")]
        let lineUps = [LineUp(players: people, events: [.win(winner: 0, source: .selfPick, value: 25, jokers: .withJokers)], started: true),
                       LineUp(players: other, events: [.win(winner: 0, source: .selfPick, value: 25, jokers: .withJokers)], started: true)]
        let session = Session(startedAt: now, firstHandAt: now, endedAt: now, lineUps: lineUps)
        let rows = Standings.compute(sessions: [session], crew: [], range: .allTime, calendar: utc)
        #expect(rows.first?.name == "Linda" && rows.first?.wins == 2)
        #expect(rows.count == 5)
    }
}
