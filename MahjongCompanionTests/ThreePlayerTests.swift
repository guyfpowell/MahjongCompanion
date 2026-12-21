import Foundation
import Testing
@testable import MahjongCompanion

private let three = ["Linda", "Priya", "Joan"]

/// Three players: Linda (0) is East, then Priya (1) South, Joan (2) West. North is empty.
private func threeGame(_ events: [GameEvent], limit: Int? = nil, hotWall: Bool = false) -> Game {
    Game(playerNames: three,
         settings: GameSettings(lossLimit: limit, jokerlessDoubles: true, hotWall: hotWall),
         events: events)
}

@Suite("Three players")
struct ThreePlayerEngineTests {
    @Test func threeNamesMakeAThreeSeatTable() {
        let game = threeGame([])
        #expect(game.seats == 3)
        #expect(game.state.sitter == nil)
        #expect(game.state.seated == [0, 1, 2])
    }

    @Test func theDealPassesEastSouthWestEast() {
        var game = threeGame([])
        var easts: [Int] = []
        for _ in 0..<4 {
            easts.append(game.state.east)
            game.append(.wallGame)
        }
        #expect(easts == [0, 1, 2, 0])
    }

    @Test func aDiscardPaysDoubleAndTheOtherPaysSingle() {
        // Priya wins on Joan's discard: Joan pays 50, Linda pays 25.
        let state = threeGame([.win(winner: 1, source: .discard(from: 2), value: 25, jokers: .withJokers)]).state
        #expect(state.balances == [-25, 75, -50])
        #expect(state.payments[0].map(\.payer).sorted() == [0, 2])
    }

    @Test func aSelfPickedWinMakesBothPayDouble() {
        let state = threeGame([.win(winner: 0, source: .selfPick, value: 25, jokers: .withJokers)]).state
        #expect(state.balances == [100, -50, -50])
    }

    @Test func aJokerlessWinDoublesTheBase() {
        let state = threeGame([.win(winner: 1, source: .discard(from: 2), value: 25, jokers: .jokerless)]).state
        #expect(state.balances == [-50, 150, -100])
    }

    @Test func aWallGamePaysNothingAndMovesEast() {
        let state = threeGame([.wallGame]).state
        #expect(state.balances == [0, 0, 0])
        #expect(state.east == 1)
    }

    @Test func theHotWallMakesTheThrowerPayFourTimesAlone() {
        let state = threeGame([.win(winner: 1, source: .discard(from: 2), value: 25, jokers: .withJokers,
                                    thrownInHotWall: true)], hotWall: true).state
        #expect(state.balances == [0, 100, -100])
    }

    @Test func thePieLimitAppliesToEachPlayer() {
        // A $0.60 pie. Joan pays 50, then only the 10 she has left.
        let win = GameEvent.win(winner: 0, source: .discard(from: 2), value: 25, jokers: .withJokers)
        let game = threeGame([win, win], limit: 60)
        let state = game.state
        #expect(state.balances == [110, -50, -60])
        #expect(state.payments[1].map(\.paid).sorted() == [10, 25])
        #expect(state.lossRoom(for: 2, settings: game.settings) == 0)
    }

    @Test func settleUpTotalsMatchTheBalances() {
        let win = GameEvent.win(winner: 0, source: .discard(from: 2), value: 25, jokers: .withJokers)
        let game = threeGame([win, win], limit: 60)
        #expect(game.settleUp == [Transfer(from: 2, to: 0, amount: 60), Transfer(from: 1, to: 0, amount: 50)])
        #expect(game.settleUp.reduce(0) { $0 + $1.amount } == 110)
    }

    @Test func aSessionMixingThreeFourAndFivePlayersTotalsById() {
        let linda = Player(name: "Linda"), priya = Player(name: "Priya"), joan = Player(name: "Joan")
        let bev = Player(name: "Bev"), ruth = Player(name: "Ruth")
        let win = GameEvent.win(winner: 0, source: .selfPick, value: 25, jokers: .withJokers)
        func lineUp(_ players: [Player]) -> LineUp {
            LineUp(players: players, settings: GameSettings(lossLimit: nil), events: [win], started: true)
        }
        let session = Session(startedAt: Date(), firstHandAt: Date(),
                              lineUps: [lineUp([linda, priya, joan]),
                                        lineUp([linda, priya, joan, bev]),
                                        lineUp([linda, priya, joan, bev, ruth])])
        let totals = session.totals
        #expect(totals.players.map(\.name) == ["Linda", "Priya", "Joan", "Bev", "Ruth"])
        // Linda self-picks once in each game: 2, 3 and 3 payers at 50 each (Ruth sits out the five-player hand).
        #expect(totals.balances == [400, -150, -150, -100, 0])
        #expect(totals.balances.reduce(0, +) == 0)
    }
}
