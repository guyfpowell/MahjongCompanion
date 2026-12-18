import Foundation
import Testing
@testable import MahjongCompanion

private let five = ["Linda", "Priya", "Joan", "Bev", "Ruth"]

/// Hand 0 with five players: Linda (0) is East and Ruth (4) sits out.
private func fiveGame(_ events: [GameEvent], bet: Int? = nil, limit: Int? = nil,
                  sitterBets: Bool = true, hotWall: Bool = false,
                  setups: [HandSetupEntry]? = nil) -> Game {
    Game(playerNames: five,
         settings: GameSettings(lossLimit: limit, jokerlessDoubles: true, hotWall: hotWall,
                                sitterOutBets: sitterBets),
         events: events,
         handSetups: setups ?? (bet.map { [HandSetupEntry(hand: 0, sitter: nil, bet: $0)] } ?? []))
}

@Suite("Five players")
struct FivePlayerEngineTests {
    @Test func eastAndTheSitterOutMoveOneSeatEachHand() {
        var game = fiveGame([])
        var easts: [Int] = [], sitters: [Int?] = []
        for _ in 0..<6 {
            easts.append(game.state.east)
            sitters.append(game.state.sitter)
            game.append(.wallGame)
        }
        #expect(easts == [0, 1, 2, 3, 4, 0])
        #expect(sitters == [4, 0, 1, 2, 3, 4])           // always the seat before East
    }

    @Test func fourPlayersNeverHaveASitter() {
        let four = Game(playerNames: ["A", "B", "C", "D"])
        #expect(four.state.sitter == nil)
        #expect(four.state.seated == [0, 1, 2, 3])
        #expect(four.seats == 4)
    }

    @Test func theSitterOutDoesNotPayAWin() {
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)]).state
        #expect(state.balances == [-25, 100, -25, -50, 0])
        #expect(state.payments[0].map(\.payer).sorted() == [0, 2, 3])
    }

    @Test func eastMovesOnAfterAHand() {
        let state = fiveGame([.wallGame]).state
        #expect(state.east == 1)
        #expect(state.sitter == 0)
        #expect(state.seated == [1, 2, 3, 4])
    }

    // MARK: Betting

    @Test func pickWinsByDiscard() {
        // Ruth bets on Priya, who wins on Bev's discard. Everyone who pays Priya pays Ruth the same.
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)], bet: 1).state
        #expect(state.balances == [-50, 100, -50, -100, 100])
        let bets = state.payments[0].filter(\.isBet)
        #expect(bets.map(\.payee) == [4, 4, 4])
        #expect(bets.map(\.paid) == [25, 25, 50])
        #expect(state.balances.reduce(0, +) == 0)
    }

    @Test func pickWinsSelfPicked() {
        let state = fiveGame([.win(winner: 1, source: .selfPick, value: 30, jokers: .withJokers)], bet: 1).state
        #expect(state.balances == [-120, 180, -120, -120, 180])
    }

    @Test func pickWinsOnAHotWallDiscard() {
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers,
                               thrownInHotWall: true)], bet: 1, hotWall: true).state
        // Bev pays 4 x 25 to Priya, and the same again to Ruth.
        #expect(state.balances == [0, 100, 0, -200, 100])
    }

    @Test func pickLosesAndTheBettorPaysTheWinnerOneBase() {
        // Ruth bets on Joan; Priya wins on Bev's discard.
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)], bet: 2).state
        #expect(state.balances == [-25, 125, -25, -50, -25])
        #expect(state.payments[0].last == Payment(payer: 4, payee: 1, owed: 25, paid: 25, isBet: true))
    }

    @Test func pickLosesWithNoJokersDoublesTheBase() {
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .jokerless)], bet: 2).state
        // Base is 50 with the no-jokers bonus, so Ruth pays 50.
        #expect(state.balances[4] == -50)
        #expect(state.balances.reduce(0, +) == 0)
    }

    @Test func pickLosesAgainstASelfPickedWinPaysDouble() {
        // The winner picked their own tile, so Ruth pays 2 x 30.
        let state = fiveGame([.win(winner: 1, source: .selfPick, value: 30, jokers: .withJokers)], bet: 2).state
        #expect(state.balances == [-60, 240, -60, -60, -60])
    }

    @Test func noBetMeansTheBettorPaysAndCollectsNothing() {
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)]).state
        #expect(state.balances[4] == 0)
        #expect(state.payments[0].allSatisfy { !$0.isBet })
    }

    @Test func wallGameWithABetMovesNothing() {
        let state = fiveGame([.wallGame], bet: 1).state
        #expect(state.balances == [0, 0, 0, 0, 0])
    }

    @Test func aProblemRulingIgnoresTheBet() {
        let rulings: [GameEvent] = [
            .wrongTileNamed(by: 3, winner: 1, value: 25),
            .falseMahjong(by: 3, survivor: 1, value: 25),
        ]
        for ruling in rulings {
            let state = fiveGame([ruling], bet: 1).state
            #expect(state.balances[4] == 0)
            #expect(state.payments[0].allSatisfy { !$0.isBet })
        }
        let abandoned = fiveGame([.abandoned(caller: 2)], bet: 1).state
        #expect(abandoned.balances == [0, 0, 0, 0, 0])
    }

    @Test func theBettorIsCappedByThePie() {
        // $0.30 pie. Ruth backs Joan; Priya picks her own tile and everyone owes $0.50 (capped to $0.30),
        // and Ruth owes 2 x $0.25 = $0.50, capped to $0.30.
        let first = fiveGame([.win(winner: 1, source: .selfPick, value: 25, jokers: .withJokers)], bet: 2, limit: 30)
        #expect(first.balances[4] == -30)
        #expect(first.state.payments[0].last == Payment(payer: 4, payee: 1, owed: 50, paid: 30, isBet: true))

        // Out of pie, Ruth pays nothing more on a later hand where she sits out and backs the wrong player.
        var again = first
        again.append(.wallGame)                                    // hand 1: Linda sits out
        again.append(.wallGame)                                    // hand 2: Priya sits out
        again.append(.wallGame)                                    // hand 3: Joan sits out
        again.append(.wallGame)                                    // hand 4: Bev sits out
        // hand 5: Ruth sits out again; this time Ruth backs Joan and Priya wins on a discard.
        let hand = again.state.handsEnded
        #expect(hand == 5 && again.state.sitter == 4)
        again.setBet(2, inHand: 5)
        again.append(.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers))
        let bet = again.state.payments.last!.last!
        #expect(bet.isBet && bet.payer == 4 && bet.paid == 0 && bet.owed == 25)
        #expect(again.balances[4] == -30)                          // never below the limit
    }

    @Test func theBettorsPaymentsCountAgainstTheLossLimitLikeAnyPlayers() {
        let state = fiveGame([.win(winner: 1, source: .selfPick, value: 25, jokers: .withJokers)],
                         bet: 2, limit: 500).state
        #expect(state.lossRoom(for: 4, settings: GameSettings(lossLimit: 500)) == 500 - 50)
    }

    @Test func sitterOutBetsOffIgnoresTheBet() {
        let state = fiveGame([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)],
                         bet: 1, sitterBets: false).state
        #expect(state.balances == [-25, 100, -25, -50, 0])
    }

    @Test func balancesAlwaysSumToZeroWithBets() {
        var events: [GameEvent] = []
        var setups: [HandSetupEntry] = []
        for hand in 0..<10 {
            let sitter = (hand % 5 + 4) % 5
            let others = (0..<5).filter { $0 != sitter }
            let winner = others[hand % 4]
            let thrower = others.first { $0 != winner }!
            setups.append(HandSetupEntry(hand: hand, sitter: nil, bet: others[(hand + 1) % 4]))
            events.append(.win(winner: winner, source: hand % 3 == 0 ? .selfPick : .discard(from: thrower),
                               value: 25, jokers: hand % 2 == 0 ? .jokerless : .withJokers))
        }
        for limit in [nil, 100, 500] as [Int?] {
            let state = fiveGame(events, limit: limit, setups: setups).state
            #expect(state.balances.reduce(0, +) == 0)
            if let limit { #expect(state.balances.allSatisfy { $0 >= -limit }) }
        }
    }

    // MARK: Swapping who sits out

    @Test func swappingTheSitterOutForOneHand() {
        var game = fiveGame([])
        game.setSitter(2, inHand: 0)
        #expect(game.state.sitter == 2)
        #expect(game.state.seated == [0, 1, 3, 4])
        game.append(.win(winner: 4, source: .discard(from: 3), value: 25, jokers: .withJokers))
        // Joan sat out, Ruth played and won: Linda, Priya, Bev paid.
        #expect(game.state.payments[0].map(\.payer).sorted() == [0, 1, 3])
        // The next hand goes back to the default (Linda, the seat before East = Priya).
        #expect(game.state.sitter == 0)
    }

    @Test func eastCannotBeSwappedOut() {
        var game = fiveGame([])
        game.setSitter(0, inHand: 0)
        #expect(game.state.sitter == 4)
    }

    @Test func swappingTheSitterDropsABetOnThem() {
        var game = fiveGame([], bet: 2)
        game.setSitter(2, inHand: 0)
        #expect(game.state.bet == nil)
    }

    @Test func undoForgetsChoicesForHandsNotYetPlayed() {
        var game = fiveGame([])
        game.append(.wallGame)
        game.setBet(3, inHand: 1)
        #expect(game.state.bet == 3)
        game.undo()                                                // back to hand 0
        #expect(game.handSetups.isEmpty)
    }

    @Test func fiveNamesNeedFiveSeats() {
        #expect(GameState.replay([], settings: GameSettings(), seats: 5).balances.count == 5)
        #expect(GameState.replay([], settings: GameSettings(), seats: 7).balances.count == 4)
    }
}

@MainActor
@Suite("Five players on the table")
struct FivePlayerStoreTests {
    private func table(_ events: [GameEvent] = [], bet: Int? = nil) -> GameStore {
        GameStore(game: fiveGame(events, bet: bet), inProgress: true)
    }

    @Test func windsSkipTheSitterOut() {
        let store = table()                                       // Linda East, Ruth sits out
        #expect(store.wind(of: 0) == .east)
        #expect(store.wind(of: 1) == .south)
        #expect(store.wind(of: 2) == .west)
        #expect(store.wind(of: 3) == .north)
        #expect(store.seated == [0, 1, 2, 3])
        #expect(store.sitter == 4)
    }

    @Test func windsAfterTheDealMoves() {
        let store = table([.wallGame, .wallGame])                 // hand 2: Joan East, Priya sits out
        #expect(store.east == 2 && store.sitter == 1)
        #expect(store.wind(of: 2) == .east)
        #expect(store.wind(of: 3) == .south)
        #expect(store.wind(of: 4) == .west)
        #expect(store.wind(of: 0) == .north)
    }

    @Test func throwersAreOnlyThePlayersAtTheTable() {
        #expect(table().others(than: 1) == [0, 2, 3])
    }

    @Test func settingTheBetAndTheSitterThroughTheStore() {
        let store = table()
        store.setBet(1)
        #expect(store.bet == 1)
        store.setBet(nil)
        #expect(store.bet == nil)
        store.setSitter(0)                                         // East can't sit out
        #expect(store.sitter == 4)
        store.setSitter(3)
        #expect(store.sitter == 3)
    }

    @Test func theBetShowsOnItsOwnLine() {
        let store = table([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)], bet: 1)
        let payments = store.state.payments[0]
        #expect(store.total(of: payments) == 100)                  // Priya collects $1.00 from the table
        #expect(store.betLine(payments, inHand: 0) == "Ruth, sitting out, collects $1.00")

        let lost = table([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)], bet: 2)
        #expect(lost.betLine(lost.state.payments[0], inHand: 0) == "Ruth, sitting out, pays $0.25")
        #expect(lost.handRows[0].bet == "Ruth, sitting out, pays $0.25")

        let none = table([.win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers)])
        #expect(none.betLine(none.state.payments[0], inHand: 0) == nil)
        #expect(none.handRows[0].bet == nil)
    }

    @Test func settingsSaveAndComeBackWithTheBet() throws {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url)
        store.startPlaying(names: five, settings: GameSettings(sitterOutBets: false))
        store.setBet(1)
        let reloaded = GameStore(fileURL: url)
        #expect(reloaded.seats == 5)
        #expect(reloaded.settings.sitterOutBets == false)
        #expect(reloaded.bet == 1)
        #expect(reloaded.names == five)
    }
}
