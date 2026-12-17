import Foundation
import Testing
@testable import MahjongCompanion

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
        .appendingPathComponent("game.json")
}

private func write(_ json: String, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(json.utf8).write(to: url)
}

@Suite("Pie row: choosing a limit")
struct LossLimitChoiceTests {
    @Test func fixedTilesSetTheLimit() {
        var choice = LossLimitChoice(limit: 500)
        #expect(choice.isSelected(.five))
        choice.select(.ten)
        #expect(choice.limit == 1000 && choice.isSelected(.ten) && !choice.isSelected(.five))
        choice.select(.noLimit)
        #expect(choice.limit == nil && choice.isSelected(.noLimit))
        choice.select(.three)
        #expect(choice.limit == 300 && choice.isSelected(.three))
    }

    @Test func otherStartsFromTheCurrentLimit() {
        var choice = LossLimitChoice(limit: 1000)
        choice.select(.other)
        #expect(choice.otherDollars == 10 && choice.limit == 1000)
    }

    @Test func otherStartsFromFiveWhenThereIsNoLimit() {
        var choice = LossLimitChoice(limit: nil)
        choice.select(.other)
        #expect(choice.otherDollars == 5 && choice.limit == 500)
    }

    @Test func otherStartsFromTheLastCustomAmount() {
        var choice = LossLimitChoice(limit: 300, otherSelected: false, customDollars: 12)
        choice.select(.other)
        #expect(choice.otherDollars == 12 && choice.limit == 1200)
    }

    @Test func customAmountSurvivesPickingAnotherTile() {
        var choice = LossLimitChoice(limit: 500)
        choice.select(.other)
        choice.raise(); choice.raise()
        #expect(choice.otherDollars == 7)
        choice.select(.noLimit)
        #expect(choice.otherDollars == nil && choice.customDollars == 7)
        choice.select(.other)
        #expect(choice.otherDollars == 7 && choice.limit == 700)
    }

    @Test func otherStaysSelectedWhenTheAmountMatchesAFixedTile() {
        var choice = LossLimitChoice(limit: 300)
        choice.select(.other)                       // starts at $3
        #expect(choice.isSelected(.other) && !choice.isSelected(.three))
        #expect(choice.limit == 300 && choice.otherDollars == 3)

        choice.raise(); choice.raise()              // $5
        #expect(choice.isSelected(.other) && !choice.isSelected(.five))
        for _ in 0..<5 { choice.raise() }           // $10
        #expect(choice.isSelected(.other) && !choice.isSelected(.ten))
        #expect(choice.limit == 1000)
    }

    @Test func amountStopsAtOneAndFiftyDollars() {
        var choice = LossLimitChoice(limit: 100, otherSelected: true)
        #expect(choice.otherDollars == 1 && !choice.canLower && choice.canRaise)
        choice.lower()
        #expect(choice.otherDollars == 1 && choice.limit == 100)

        choice = LossLimitChoice(limit: 5000, otherSelected: true)
        #expect(choice.otherDollars == 50 && choice.canLower && !choice.canRaise)
        choice.raise()
        #expect(choice.otherDollars == 50 && choice.limit == 5000)
    }

    @Test func stepButtonsDoNothingUnlessOtherIsSelected() {
        var choice = LossLimitChoice(limit: 500)
        choice.raise(); choice.lower()
        #expect(choice.limit == 500 && !choice.canLower && !choice.canRaise)
    }

    @Test func gamesSavedBeforeOtherExistedAreUnderstood() {
        #expect(LossLimitChoice(limit: 500).otherSelected == false)
        #expect(LossLimitChoice(limit: nil).isSelected(.noLimit))
        let odd = LossLimitChoice(limit: 700)       // can only have come from Other
        #expect(odd.otherDollars == 7 && odd.limit == 700)
    }
}

@MainActor
@Suite("Pie row: saving")
struct LossLimitSavingTests {
    @Test func customAmountAndOtherSelectionReturnOnTheNextLaunch() {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        var choice = LossLimitChoice(limit: 500)
        choice.select(.other)
        choice.raise(); choice.raise()              // $7
        let store = GameStore(fileURL: url)
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings(), limitChoice: choice)
        #expect(store.settings.lossLimit == 700)

        let reloaded = GameStore(fileURL: url)
        #expect(reloaded.settings.lossLimit == 700)
        #expect(reloaded.limitChoice == choice)
        #expect(reloaded.limitChoice.otherDollars == 7)
    }

    @Test func customAmountReturnsEvenIfNoneWasPickedLast() {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        var choice = LossLimitChoice(limit: 500)
        choice.select(.other)
        choice.raise()                              // $6
        choice.select(.noLimit)
        GameStore(fileURL: url).startPlaying(names: GameStore.sampleNames, settings: GameSettings(),
                                             limitChoice: choice)

        var reloaded = GameStore(fileURL: url).limitChoice
        #expect(reloaded.limit == nil && reloaded.customDollars == 6 && !reloaded.otherSelected)
        reloaded.select(.other)
        #expect(reloaded.otherDollars == 6)
    }

    @Test func otherSelectedAtFiveDollarsComesBackAsOther() {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        var choice = LossLimitChoice(limit: 500)
        choice.select(.other)                       // $5, but via Other
        GameStore(fileURL: url).startPlaying(names: GameStore.sampleNames, settings: GameSettings(),
                                             limitChoice: choice)
        let reloaded = GameStore(fileURL: url).limitChoice
        #expect(reloaded.otherSelected && !reloaded.isSelected(.five))
    }

    @Test func oldSavedGameWithoutTheNewFieldsStillLoads() throws {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try write(#"{"playerNames":["Linda","Priya","Joan","Bev"],"settings":{"lossLimit":500,"jokerlessDoubles":true,"hotWall":false},"events":[{"wallGame":{}}],"inProgress":true}"#,
                  to: url)

        let store = GameStore(fileURL: url)
        #expect(store.inProgress)
        #expect(store.names == GameStore.sampleNames)
        #expect(store.game.events == [.wallGame])
        #expect(store.limitChoice.isSelected(.five))
    }

    @Test func oldSavedGameWithAnUnusualLimitLoadsAsOther() throws {
        let url = tempFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try write(#"{"playerNames":["Linda","Priya","Joan","Bev"],"settings":{"lossLimit":700,"jokerlessDoubles":true,"hotWall":false},"events":[],"inProgress":false}"#,
                  to: url)
        #expect(GameStore(fileURL: url).limitChoice.otherDollars == 7)
    }
}

@MainActor
@Suite("Pie sticks turn red at a fifth of the limit")
struct LowPieTests {
    /// Bev has paid `loss` cents, so has `limit - loss` left.
    private func store(limit: Int, bevHasPaid loss: Int) -> GameStore {
        // A false mahjong costs the caller 2 x value, so value = loss / 2 (losses here are even).
        let events: [GameEvent] = loss > 0 ? [.falseMahjong(by: 3, survivor: 0, value: loss / 2)] : []
        return GameStore(game: Game(playerNames: GameStore.sampleNames,
                                    settings: GameSettings(lossLimit: limit), events: events),
                         inProgress: true)
    }

    @Test(arguments: [100, 700, 5000])
    func redAtExactlyAFifthLeft(limit: Int) {
        let fifth = limit / 5
        let s = store(limit: limit, bevHasPaid: limit - fifth)
        #expect(s.state.lossRoom(for: 3, settings: s.settings) == fifth)
        #expect(s.isLowOnPie(3))
        #expect(s.pie(for: 3) == .sticks(count: 1, left: fifth, isLow: true))   // the last stick, red
    }

    @Test(arguments: [100, 700, 5000])
    func notRedJustAboveAFifth(limit: Int) {
        let s = store(limit: limit, bevHasPaid: limit - limit / 5 - 2)
        #expect(!s.isLowOnPie(3))
        #expect(s.pie(for: 3) == .sticks(count: 2, left: limit / 5 + 2, isLow: false))
    }

    @Test(arguments: [100, 700, 5000])
    func outOfPieWhenNothingIsLeft(limit: Int) {
        let s = store(limit: limit, bevHasPaid: limit)
        #expect(s.state.lossRoom(for: 3, settings: s.settings) == 0)
        #expect(s.pie(for: 3) == .sticks(count: 0, left: 0, isLow: true))
    }

    @Test(arguments: [100, 700, 5000])
    func nobodyIsLowAtTheStart(limit: Int) {
        let s = store(limit: limit, bevHasPaid: 0)
        for seat in 0..<4 { #expect(!s.isLowOnPie(seat)) }
    }

    @Test func thresholdIsAFifthNotAFixedDollar() {
        // $50 limit: $5 left is well under a fifth ($10), so red, though it is more than $1.
        #expect(GameStore.isLowOnPie(room: 500, limit: 5000))
        // $1 limit: 21 cents left is more than a fifth (20 cents).
        #expect(GameStore.isLowOnPie(room: 20, limit: 100))
        #expect(!GameStore.isLowOnPie(room: 21, limit: 100))
        // $7 limit: $1.40 is exactly a fifth.
        #expect(GameStore.isLowOnPie(room: 140, limit: 700))
        #expect(!GameStore.isLowOnPie(room: 141, limit: 700))
    }

    @Test func noLimitIsNeverLow() {
        let s = GameStore(game: Game(playerNames: GameStore.sampleNames,
                                     settings: GameSettings(lossLimit: nil),
                                     events: [.falseMahjong(by: 3, survivor: 0, value: 100_000)]),
                          inProgress: true)
        #expect(!s.isLowOnPie(3))
    }
}
