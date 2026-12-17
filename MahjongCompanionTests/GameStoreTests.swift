import Foundation
import Testing
@testable import MahjongCompanion

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
        .appendingPathComponent("game.json")
}

@MainActor
@Suite("Money text")
struct MoneyTextTests {
    @Test func plainAndSigned() {
        #expect(Money.plain(440) == "$4.40")
        #expect(Money.plain(5) == "$0.05")
        #expect(Money.signed(440) == "+$4.40")
        #expect(Money.signed(-165) == "\u{2212}$1.65")
        #expect(Money.signed(0) == "$0.00")
    }
}

@MainActor
@Suite("Saving")
struct SavingTests {
    @Test func noFileMeansSetupWithBlankNames() {
        let store = GameStore(fileURL: tempFile())
        #expect(!store.inProgress)
        #expect(store.names == ["", "", "", ""])
        #expect(store.settings == GameSettings())
    }

    @Test func roundTripsNamesSettingsAndEvents() {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let settings = GameSettings(lossLimit: nil, jokerlessDoubles: false, hotWall: true)
        let store = GameStore(fileURL: url)
        store.startPlaying(names: GameStore.sampleNames, settings: settings)
        for event in GameStore.sampleEvents + [.wrongChallenge(by: 0, to: 3), .markedDead(player: 2)] {
            store.record(event)
        }

        let reloaded = GameStore(fileURL: url)
        #expect(reloaded.inProgress)
        #expect(reloaded.names == GameStore.sampleNames)
        #expect(reloaded.settings == settings)          // including "no limit" and the toggles
        #expect(reloaded.game.events == store.game.events)
        #expect(reloaded.state == store.state)
    }

    @Test func savesAfterUndoAndEdit() {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = GameStore(fileURL: url)
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        store.record(.wallGame)
        store.record(.wallGame)
        store.undo()
        #expect(GameStore(fileURL: url).game.events == [.wallGame])
    }

    @Test func corruptFileFallsBackToSetup() throws {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        #expect(!GameStore(fileURL: url).inProgress)
    }

    @Test func newNightKeepsTableButClearsHands() {
        let store = GameStore.sample
        store.newNight()
        #expect(store.game.events.isEmpty)
        #expect(store.names == GameStore.sampleNames)
        #expect(store.inProgress)
        #expect(store.balance(2) == 0)
        #expect(store.handNumber == 1)
    }
}

@MainActor
@Suite("Table and hands")
struct DisplayTests {
    @Test func pieSticksOnTheTable() {
        let store = GameStore.sample                       // Joan is East, Bev has $0.40 left of $5.00
        #expect(store.pie(for: 3) == .sticks(count: 1, left: 40, isLow: true))
        #expect(store.pie(for: 0) == .sticks(count: 4, left: 335, isLow: false))
        #expect(store.pie(for: 1) == .sticks(count: 5, left: 685, isLow: false))   // winnings never add more than five
        #expect(store.east == 2)

        #expect(GameStore.sampleBevBroke.pie(for: 3) == .sticks(count: 0, left: 0, isLow: true))
    }

    @Test func deadHandReplacesTheSticks() {
        let store = GameStore.sample
        store.record(.markedDead(player: 0))
        #expect(store.pie(for: 0) == .dead)
        #expect(store.handNumber == 7)                     // marking dead doesn't end the hand
    }

    @Test func noLimitMeansNoSticks() {
        let store = GameStore(game: Game(playerNames: GameStore.sampleNames,
                                         settings: GameSettings(lossLimit: nil),
                                         events: GameStore.sampleEvents), inProgress: true)
        #expect(store.pie(for: 3) == .unlimited)
    }

    @Test func windsFollowEast() {
        #expect(Wind(seat: 2, east: 2) == .east)
        #expect(Wind(seat: 3, east: 2) == .south)
        #expect(Wind(seat: 0, east: 2) == .west)
        #expect(Wind(seat: 1, east: 2) == .north)
        #expect(Wind(seat: 0, east: 3) == .south)
        #expect(GameStore.sample.wind(of: 3) == .south)
    }

    @Test func lastResultInAFewWords() {
        #expect(GameStore.sample.lastResult == "Priya won, $2.80")
        #expect(GameStore.sampleFresh.lastResult == nil)
        let store = GameStore(game: Game(playerNames: GameStore.sampleNames, events: [.wallGame]), inProgress: true)
        #expect(store.lastResult == "Nobody won")
    }

    @Test func nightResultCases() {
        #expect(GameStore.sample.nightResult == .winner(seat: 2, amount: 440))
        #expect(GameStore.sampleFresh.nightResult == .allSquare)

        // Priya and Bev each finish $0.50 up.
        let tied = GameStore(game: Game(playerNames: GameStore.sampleNames, events: [
            .falseMahjong(by: 0, survivor: 1, value: 25),
            .falseMahjong(by: 2, survivor: 3, value: 25),
        ]), inProgress: true)
        #expect(tied.nightResult == .honoursEven(amount: 50))
    }

    @Test func previewDoesNotChangeTheLog() {
        let store = GameStore.sample
        let event = GameEvent.win(winner: 2, source: .discard(from: 3), value: 25, jokers: .jokerless)
        let made = store.payments(for: event)
        #expect(made.first { $0.payer == 3 } == Payment(payer: 3, payee: 2, owed: 100, paid: 40))
        #expect(store.game.events.count == 6)
        store.record(event)
        #expect(store.balances == [-215, 135, 580, -500])
    }

    @Test func previewOfACorrection() {
        let store = GameStore.sample
        let corrected = GameEvent.win(winner: 1, source: .discard(from: 3), value: 50, jokers: .withJokers)
        let made = store.payments(for: corrected, replacing: 0)
        #expect(made.first { $0.payer == 3 }?.paid == 100)
        #expect(store.game.events[0] != corrected)
    }

    @Test func rulingsInPlainWords() {
        let store = GameStore(game: Game(playerNames: GameStore.sampleNames), inProgress: true)
        #expect(store.ruling(for: .falseMahjong(by: 2, survivor: 0, value: 25))
                == Ruling(headline: "Joan pays Linda", amount: 50, note: "Then deal again."))
        #expect(store.ruling(for: .markedDead(player: 3))
                == Ruling(headline: "Bev is dead", amount: nil,
                          note: "Bev still pays if someone wins. Play carries on."))
        #expect(store.ruling(for: .wrongChallenge(by: 0, to: 1))
                == Ruling(headline: "Linda pays Priya", amount: 50, note: "Play carries on."))
        #expect(store.ruling(for: .abandoned(caller: 1))
                == Ruling(headline: "Hand abandoned", amount: nil, note: "Nobody pays. Then deal again."))
    }

    @Test func rulingSaysWhenThePieRunsOut() {
        // Bev has $0.40 left and would owe 4 x $0.30 = $1.20.
        let store = GameStore.sample
        let ruling = store.ruling(for: .wrongTileNamed(by: 3, winner: 0, value: 30))
        #expect(ruling == Ruling(headline: "Bev pays Linda", amount: 40,
                                 note: "That\u{2019}s all the pie Bev has left, out of $1.20 owed. Then deal again."))
    }

    @Test func handRowsAreNewestFirstAndNumberedByHand() {
        let store = GameStore(game: Game(playerNames: GameStore.sampleNames), inProgress: true)
        store.record(.wrongChallenge(by: 0, to: 3))
        store.record(.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers))
        store.record(.wallGame)

        let rows = store.handRows
        #expect(rows.map(\.id) == [2, 1, 0])
        #expect(rows.map(\.handNumber) == [2, 1, 1])
        #expect(rows.map(\.isWin) == [false, true, false])
        #expect(rows[1].title == "Priya won")
        #expect(rows[1].detail == "25 hand, Bev threw it")
        #expect(rows[1].art == .wind(.south))           // Priya, in the first hand, with Linda East
    }

    @Test func correctingAnOldHandRecalculatesBalances() {
        let store = GameStore.sample
        store.replaceEvent(at: 0, with: .win(winner: 0, source: .discard(from: 3), value: 30, jokers: .withJokers))
        #expect(store.balances.reduce(0, +) == 0)
        #expect(store.game.events.count == 6)
        #expect(store.balance(0) != -165)
    }

    @Test func standingsAndShareText() {
        let store = GameStore.sample
        #expect(store.standings.map(\.name) == ["Joan", "Priya", "Linda", "Bev"])
        #expect(store.standings.map(\.wins) == [2, 2, 1, 0])
        #expect(store.transfers.map(store.transferText)
                == ["Bev pays Joan $4.40", "Linda pays Priya $1.65", "Bev pays Priya $0.20"])
        #expect(store.shareText.contains("Bev pays Joan $4.40"))
        #expect(store.shareText.contains("Joan +$4.40, 2 wins"))
    }
}

extension GameStore {
    fileprivate var balances: [Int] { state.balances }
}
