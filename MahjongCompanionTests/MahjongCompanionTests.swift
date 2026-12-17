import Testing
@testable import MahjongCompanion

private let linda = 0, priya = 1, joan = 2, bev = 3

private func newGame(_ settings: GameSettings = GameSettings(), _ events: [GameEvent] = []) -> Game {
    Game(playerNames: ["Linda", "Priya", "Joan", "Bev"], settings: settings, events: events)
}

private func discardWin(_ winner: Int, from thrower: Int, _ value: Int,
                        _ jokers: JokerType = .withJokers, hotWall: Bool = false) -> GameEvent {
    .win(winner: winner, source: .discard(from: thrower), value: value, jokers: jokers, thrownInHotWall: hotWall)
}

private func selfPick(_ winner: Int, _ value: Int, _ jokers: JokerType = .withJokers) -> GameEvent {
    .win(winner: winner, source: .selfPick, value: value, jokers: jokers)
}

/// The six-hand scenario from the spec.
private let scenario: [GameEvent] = [
    discardWin(priya, from: bev, 25),
    .wallGame,
    selfPick(joan, 30, .jokerless),
    discardWin(linda, from: bev, 25),
    discardWin(joan, from: bev, 50, .singlesAndPairs),
    discardWin(priya, from: bev, 35, .jokerless),
]

@Suite("Spec scenario")
struct ScenarioTests {
    @Test func sixHands() {
        let game = newGame(GameSettings(), scenario)
        #expect(game.balances == [-165, 185, 440, -460])
        #expect(game.east == joan)
        #expect(game.settleUp == [
            Transfer(from: bev, to: joan, amount: 440),
            Transfer(from: linda, to: priya, amount: 165),
            Transfer(from: bev, to: priya, amount: 20),
        ])
    }

    @Test func runningBalancesAfterEachHand() {
        let expected = [
            [-25, 100, -25, -50],
            [-25, 100, -25, -50],
            [-145, -20, 335, -170],
            [-45, -45, 310, -220],
            [-95, -95, 510, -320],
            [-165, 185, 440, -460],
        ]
        for (i, balances) in expected.enumerated() {
            #expect(newGame(GameSettings(), Array(scenario[...i])).balances == balances)
        }
    }

    @Test func lossLimitCapsSeventhHand() {
        let game = newGame(GameSettings(), scenario + [discardWin(joan, from: bev, 25, .jokerless)])
        #expect(game.balances == [-215, 135, 580, -500])
        let payment = game.state.payments.last?.first { $0.payer == bev }
        #expect(payment == Payment(payer: bev, payee: joan, owed: 100, paid: 40))
    }
}

@Suite("Win types")
struct WinTests {
    @Test func discardWithJokers() {
        #expect(newGame(GameSettings(), [discardWin(priya, from: bev, 25)]).balances == [-25, 100, -25, -50])
    }

    @Test func discardJokerlessDoubles() {
        #expect(newGame(GameSettings(), [discardWin(linda, from: joan, 10, .jokerless)]).balances == [80, -20, -40, -20])
    }

    @Test func discardJokerlessWithDoublingOff() {
        let settings = GameSettings(jokerlessDoubles: false)
        #expect(newGame(settings, [discardWin(linda, from: joan, 10, .jokerless)]).balances == [40, -10, -20, -10])
    }

    @Test func singlesAndPairsNeverDoubles() {
        #expect(newGame(GameSettings(), [discardWin(linda, from: joan, 10, .singlesAndPairs)]).balances == [40, -10, -20, -10])
        #expect(newGame(GameSettings(), [selfPick(linda, 10, .singlesAndPairs)]).balances == [60, -20, -20, -20])
    }

    @Test func selfPickWithJokers() {
        #expect(newGame(GameSettings(), [selfPick(linda, 10)]).balances == [60, -20, -20, -20])
    }

    @Test func selfPickJokerless() {
        #expect(newGame(GameSettings(), [selfPick(linda, 10, .jokerless)]).balances == [120, -40, -40, -40])
    }

    @Test func hotWallOn() {
        let settings = GameSettings(hotWall: true)
        #expect(newGame(settings, [discardWin(linda, from: joan, 25, hotWall: true)]).balances == [100, 0, -100, 0])
        #expect(newGame(settings, [discardWin(linda, from: joan, 25, .jokerless, hotWall: true)]).balances == [200, 0, -200, 0])
    }

    @Test func hotWallFlagIgnoredWhenSettingOff() {
        #expect(newGame(GameSettings(), [discardWin(linda, from: joan, 25, hotWall: true)]).balances == [100, -25, -50, -25])
    }

    @Test func hotWallOnButNotThrownThere() {
        let settings = GameSettings(hotWall: true)
        #expect(newGame(settings, [discardWin(linda, from: joan, 25)]).balances == [100, -25, -50, -25])
    }
}

@Suite("Other events")
struct OtherEventTests {
    @Test func wallGameAndAbandonedPayNothingButEndHand() {
        let game = newGame(GameSettings(), [.wallGame, .abandoned(caller: priya)])
        #expect(game.balances == [0, 0, 0, 0])
        #expect(game.east == joan)
    }

    @Test func wrongTileNamed() {
        let game = newGame(GameSettings(), [.wrongTileNamed(by: bev, winner: priya, value: 25)])
        #expect(game.balances == [0, 100, 0, -100])
        #expect(game.east == priya)
    }

    @Test func falseMahjong() {
        let game = newGame(GameSettings(), [.falseMahjong(by: joan, survivor: linda, value: 25)])
        #expect(game.balances == [50, 0, -50, 0])
        #expect(game.east == priya)
    }

    @Test func wrongChallengePaysFiftyAndDoesNotEndHand() {
        let game = newGame(GameSettings(), [.wrongChallenge(by: priya, to: bev)])
        #expect(game.balances == [0, -50, 0, 50])
        #expect(game.east == linda)
        #expect(game.state.handsEnded == 0)
    }

    @Test func eastMovesOneSeatEveryEndedHandAndWraps() {
        var game = newGame()
        for expected in [1, 2, 3, 0, 1] {
            game.append(discardWin(joan, from: bev, 25))
            #expect(game.east == expected)
        }
    }

    @Test func deadPlayerStillPaysAndStatusClears() {
        var game = newGame(GameSettings(), [.markedDead(player: bev)])
        #expect(game.state.dead == [bev])
        #expect(game.state.handsEnded == 0)
        game.append(.wrongChallenge(by: linda, to: joan))
        #expect(game.state.dead == [bev])
        game.append(discardWin(linda, from: joan, 25))
        #expect(game.state.dead.isEmpty)
        // Bev, though dead, paid the winner.
        #expect(game.state.payments.last?.contains { $0.payer == bev && $0.paid == 25 } == true)
        #expect(game.balances == [100 - 50, -25, -50 + 50, -25])
    }
}

@Suite("Loss limit")
struct LossLimitTests {
    @Test func winningsRaiseWhatAPlayerCanLose() {
        let settings = GameSettings(lossLimit: 100)
        // Bev self-picks: each pays 100 (cap is 100 + 0). Bev is at +300.
        // Then Bev names a wrong tile worth 4 x 100 = 400 to Joan; cap is 100 + 300.
        let game = newGame(settings, [selfPick(bev, 50), .wrongTileNamed(by: bev, winner: joan, value: 100)])
        #expect(game.balances == [-100, -100, 300, -100])
    }

    @Test func nilLimitIsUncapped() {
        let game = newGame(GameSettings(lossLimit: nil), [.wrongTileNamed(by: bev, winner: joan, value: 1000)])
        #expect(game.balances == [0, 0, 4000, -4000])
    }

    @Test func playerAtLimitPaysNothing() {
        let settings = GameSettings(lossLimit: 100)
        let game = newGame(settings, [.wrongTileNamed(by: bev, winner: joan, value: 25),
                                      .wrongTileNamed(by: bev, winner: joan, value: 25)])
        #expect(game.balances == [0, 0, 100, -100])
        let second = game.state.payments[1].first
        #expect(second == Payment(payer: bev, payee: joan, owed: 100, paid: 0))
    }

    @Test func capAppliesToWrongChallenge() {
        let settings = GameSettings(lossLimit: 30)
        #expect(newGame(settings, [.wrongChallenge(by: priya, to: bev)]).balances == [0, -30, 0, 30])
    }
}

@Suite("Undo and editing")
struct HistoryTests {
    @Test func undoRestoresPreviousState() {
        var game = newGame(GameSettings(), scenario)
        let before = newGame(GameSettings(), Array(scenario.dropLast())).balances
        #expect(game.undo() == scenario.last)
        #expect(game.balances == before)
        #expect(game.east == priya) // five hands ended
    }

    @Test func undoOnEmptyLogIsHarmless() {
        var game = newGame()
        #expect(game.undo() == nil)
        #expect(game.balances == [0, 0, 0, 0])
    }

    @Test func undoWrongChallengeKeepsEast() {
        var game = newGame(GameSettings(), [.wallGame, .wrongChallenge(by: linda, to: bev)])
        game.undo()
        #expect(game.east == priya)
        #expect(game.balances == [0, 0, 0, 0])
    }

    @Test func editingOldHandRecalculatesLaterHands() {
        var game = newGame(GameSettings(), scenario)
        game.replace(at: 0, with: discardWin(linda, from: bev, 30))
        let expected = newGame(GameSettings(), [discardWin(linda, from: bev, 30)] + scenario.dropFirst()).balances
        #expect(game.balances == expected)
        #expect(game.balances.reduce(0, +) == 0)
    }

    @Test func editingSingleHandGivesNewPayments() {
        var game = newGame(GameSettings(), [discardWin(priya, from: bev, 25)])
        game.replace(at: 0, with: discardWin(linda, from: joan, 30))
        #expect(game.balances == [120, -30, -60, -30])
    }

    @Test func editingChangesLaterLossLimitCaps() {
        let settings = GameSettings(lossLimit: 100)
        var game = newGame(settings, [discardWin(joan, from: bev, 50), discardWin(joan, from: bev, 25)])
        // Hand 1: Bev owes 100, pays 100. Hand 2: Bev is at the limit and pays 0.
        #expect(game.state.payments[1].first { $0.payer == bev }?.paid == 0)
        game.replace(at: 0, with: discardWin(joan, from: bev, 10))
        // Hand 1: Bev pays 20. Hand 2: Bev owes 50 with 80 of room, so pays 50.
        #expect(game.state.payments[1].first { $0.payer == bev }?.paid == 50)
        #expect(game.balances.reduce(0, +) == 0)
    }

    @Test func removeAndInsertEarlierHand() {
        var game = newGame(GameSettings(), scenario)
        game.remove(at: 1) // drop the wall game: East ends one seat earlier
        #expect(game.east == priya)
        #expect(game.balances == [-165, 185, 440, -460])
        game.insert(.wallGame, at: 1)
        #expect(game.east == joan)
        #expect(game.balances == [-165, 185, 440, -460])
    }

    @Test func outOfRangeEditsAreRejected() {
        var game = newGame(GameSettings(), [.wallGame])
        let replaced = game.replace(at: 5, with: .wallGame)
        let removed = game.remove(at: -1)
        let inserted = game.insert(.wallGame, at: 3)
        #expect(!replaced)
        #expect(!removed)
        #expect(!inserted)
        #expect(game.events == [.wallGame])
    }
}

@Suite("Settle up")
struct SettleUpTests {
    @Test func everyoneEvenMeansNoTransfers() {
        #expect(Game.settleUp(balances: [0, 0, 0, 0]).isEmpty)
    }

    @Test func largestDebtorPaysLargestCreditor() {
        let transfers = Game.settleUp(balances: [-100, 300, -200, 0])
        #expect(transfers == [Transfer(from: joan, to: priya, amount: 200),
                              Transfer(from: linda, to: priya, amount: 100)])
    }

    @Test func tiesGoToLowestSeat() {
        let transfers = Game.settleUp(balances: [-50, -50, 50, 50])
        #expect(transfers == [Transfer(from: linda, to: joan, amount: 50),
                              Transfer(from: priya, to: bev, amount: 50)])
    }

    @Test func transfersSettleEveryBalance() {
        var generator = SeededGenerator(seed: 7)
        for _ in 0..<100 {
            let game = randomGame(&generator)
            var net = game.balances
            for t in game.settleUp {
                net[t.from] += t.amount
                net[t.to] -= t.amount
            }
            #expect(net == [0, 0, 0, 0])
        }
    }
}

// MARK: - Invariants

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state ^ (state >> 29)
    }
}

private func randomEvent(_ g: inout SeededGenerator) -> GameEvent {
    let a = Int.random(in: 0..<4, using: &g)
    let b = (a + Int.random(in: 1..<4, using: &g)) % 4
    let value = [25, 30, 35, 50, 75, 100].randomElement(using: &g) ?? 25
    let jokers = [JokerType.withJokers, .jokerless, .singlesAndPairs].randomElement(using: &g) ?? .withJokers
    switch Int.random(in: 0..<8, using: &g) {
    case 0: return discardWin(a, from: b, value, jokers)
    case 1: return selfPick(a, value, jokers)
    case 2: return discardWin(a, from: b, value, jokers, hotWall: true)
    case 3: return .wallGame
    case 4: return .wrongTileNamed(by: a, winner: b, value: value)
    case 5: return .falseMahjong(by: a, survivor: b, value: value)
    case 6: return .wrongChallenge(by: a, to: b)
    default: return .abandoned(caller: a)
    }
}

private func randomGame(_ g: inout SeededGenerator) -> Game {
    let limits: [Int?] = [500, 100, 50, nil]
    let settings = GameSettings(lossLimit: limits.randomElement(using: &g) ?? 500,
                                jokerlessDoubles: Bool.random(using: &g),
                                hotWall: Bool.random(using: &g))
    return newGame(settings, (0..<40).map { _ in randomEvent(&g) })
}

@Suite("Invariants")
struct InvariantTests {
    @Test func balancesAlwaysSumToZero() {
        var generator = SeededGenerator(seed: 42)
        for _ in 0..<300 {
            let game = randomGame(&generator)
            // Check after every prefix, which also exercises undo at every step.
            for n in 0...game.events.count {
                let prefix = newGame(game.settings, Array(game.events.prefix(n)))
                #expect(prefix.balances.reduce(0, +) == 0)
            }
        }
    }

    @Test func nobodyEverFallsBelowTheLossLimit() {
        var generator = SeededGenerator(seed: 99)
        for _ in 0..<300 {
            let game = randomGame(&generator)
            guard let limit = game.settings.lossLimit else { continue }
            #expect(game.balances.allSatisfy { $0 >= -limit })
        }
    }

    @Test func paidNeverExceedsOwed() {
        var generator = SeededGenerator(seed: 5)
        for _ in 0..<100 {
            let game = randomGame(&generator)
            for payment in game.state.payments.joined() {
                #expect(payment.paid >= 0 && payment.paid <= payment.owed)
            }
        }
    }
}
