import Foundation
import Testing
@testable import MahjongCompanion

@MainActor
@Suite("Payments owed and history")
struct PaymentsTests {
    private func make() -> (GameStore, URL, TestClock, [Player]) {
        let clock = TestClock()
        let url = tempLibraryURL()
        let store = GameStore(fileURL: url, now: { clock.date })
        let players = ["Linda", "Priya", "Joan", "Bev"].map { Player(name: $0) }
        return (store, url, clock, players)
    }

    /// One session where `winner` (a seat) picks their own tile for $0.25: everyone else owes $0.50.
    @discardableResult
    private func play(_ store: GameStore, _ clock: TestClock, _ players: [Player], winner: Int,
                      end: Bool = true) -> UUID {
        store.startSession()
        store.startPlaying(names: players.map(\.name), settings: GameSettings(), players: players)
        store.record(.win(winner: winner, source: .selfPick, value: 25, jokers: .withJokers))
        let id = store.session!.id
        if end { store.endSession() }
        return id
    }

    @Test func aSessionSettlesInTheFewestPayments() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 2)
        let records = store.paymentRecords(for: store.library.sessions[0])
        #expect(records.count == 3)
        #expect(records.allSatisfy { $0.to.name == "Joan" && $0.amount == 50 && !$0.paid })
        #expect(Set(records.map(\.from.name)) == ["Linda", "Priya", "Bev"])
    }

    @Test func tickingAPaymentIsRememberedAndCanBeUndone() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 2)
        let record = store.paymentRecords(for: store.library.sessions[0])[0]
        store.setPaid(true, record)
        #expect(store.paymentRecords(for: store.library.sessions[0]).filter(\.paid).count == 1)

        let reloaded = GameStore(fileURL: url, now: { clock.date })
        #expect(reloaded.paymentRecords(for: reloaded.library.sessions[0]).filter(\.paid).map(\.key) == [record.key])
        reloaded.setPaid(false, record)
        #expect(reloaded.paymentRecords(for: reloaded.library.sessions[0]).allSatisfy { !$0.paid })
    }

    @Test func stillOwedGroupsByWhoOwesWithTheSessionDate() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 2)
        let groups = store.stillOwed()
        #expect(groups.count == 3)
        #expect(Set(groups.map(\.player.name)) == ["Linda", "Priya", "Bev"])
        #expect(groups.allSatisfy { $0.total == 50 && $0.payments.count == 1 })
        #expect(groups[0].payments[0].sessionDate == Standings.date(of: store.library.sessions[0]))
        #expect(store.owedSummary.total == 150 && store.owedSummary.count == 3)
    }

    @Test func tickedPaymentsLeaveStillOwed() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 2)
        let groups = store.stillOwed()
        store.setPaid(true, groups[0].payments[0])
        #expect(store.stillOwed().count == 2)
        #expect(store.owedSummary.count == 2)
        // A payment ticked a moment ago stays on screen, struck through, until the screen is left.
        let keep = Set([groups[0].payments[0].key])
        let shown = store.stillOwed(alsoShowing: keep)
        #expect(shown.count == 3)
        #expect(shown.flatMap(\.payments).filter(\.paid).count == 1)
        #expect(shown.map(\.total).reduce(0, +) == 100)             // but it no longer counts as owed
    }

    @Test func aRunningSessionIsNotStillOwedYet() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 0, end: false)
        #expect(store.stillOwed().isEmpty)
        store.endSession()
        #expect(store.stillOwed().count == 3)
    }

    @Test func nightsStaySeparate() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 2)                       // Bev owes Joan $0.50
        clock.advance(hours: 24)
        play(store, clock, players, winner: 3)                       // Joan owes Bev $0.50
        let groups = store.stillOwed()
        // Not netted to nothing: both debts are still there, each on its own night.
        #expect(store.owedSummary.count == 6)
        let bev = groups.first { $0.player.name == "Bev" }!
        let joan = groups.first { $0.player.name == "Joan" }!
        #expect(bev.payments.map(\.to.name) == ["Joan"] && bev.total == 50)
        #expect(joan.payments.map(\.to.name) == ["Bev"] && joan.total == 50)
        #expect(Set(bev.payments.map(\.sessionID)) != Set(joan.payments.map(\.sessionID)))
    }

    @Test func theSameDebtOnTwoNightsIsTwoRows() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 2)
        clock.advance(hours: 24)
        play(store, clock, players, winner: 2)
        let bev = store.stillOwed().first { $0.player.name == "Bev" }!
        #expect(bev.payments.count == 2 && bev.total == 100)
        #expect(bev.payments[0].sessionDate > bev.payments[1].sessionDate)  // newest first
    }

    @Test func historyIsNewestFirstAndSkipsEmptyAndRunningSessions() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let first = play(store, clock, players, winner: 0)
        clock.advance(hours: 48)
        let second = play(store, clock, players, winner: 1)
        clock.advance(hours: 48)
        play(store, clock, players, winner: 2, end: false)           // still running
        #expect(store.endedSessions.map(\.id) == [second, first])
    }

    @Test func aSessionNamesItsWinner() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        play(store, clock, players, winner: 1)
        let session = store.library.sessions[0]
        #expect(session.resultTitle == "Priya won")
        #expect(session.topAmount == 150)
        #expect(session.allHands == 1 && session.tableCount == 1)
    }

    @Test func allSquareAndHonoursEven() {
        let players = ["A", "B", "C", "D"].map { Player(name: $0) }
        let square = Session(startedAt: Date(), lineUps: [LineUp(players: players, events: [.wallGame], started: true)])
        #expect(square.resultTitle == "All square" && square.topAmount == nil)
        let tied = Session(startedAt: Date(), lineUps: [LineUp(players: players, events: [
            .falseMahjong(by: 0, survivor: 1, value: 25), .falseMahjong(by: 2, survivor: 3, value: 25)], started: true)])
        #expect(tied.resultTitle == "Honours even" && tied.topAmount == 50)
    }

    @Test func settleUpAcrossLineUpsMakesOneSetOfPayments() {
        let (store, url, clock, players) = make()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        store.startSession()
        store.startPlaying(names: players.map(\.name), settings: GameSettings(), players: players)
        store.record(.win(winner: 2, source: .selfPick, value: 25, jokers: .withJokers))
        store.changePlayers()
        store.startPlaying(names: players.map(\.name), settings: GameSettings(), players: players)
        store.record(.win(winner: 2, source: .selfPick, value: 25, jokers: .withJokers))
        let records = store.paymentRecords(for: store.session!)
        #expect(records.count == 3)                                  // one payment each, not two
        #expect(records.allSatisfy { $0.amount == 100 })
        _ = clock
    }
}
