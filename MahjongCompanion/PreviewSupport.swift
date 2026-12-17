import SwiftUI

/// Sample data for previews and tests: the six-hand game from the engine tests.
extension GameStore {
    static let sampleNames = ["Linda", "Priya", "Joan", "Bev"]

    static let sampleEvents: [GameEvent] = [
        .win(winner: 1, source: .discard(from: 3), value: 25, jokers: .withJokers),
        .wallGame,
        .win(winner: 2, source: .selfPick, value: 30, jokers: .jokerless),
        .win(winner: 0, source: .discard(from: 3), value: 25, jokers: .withJokers),
        .win(winner: 2, source: .discard(from: 3), value: 50, jokers: .singlesAndPairs),
        .win(winner: 1, source: .discard(from: 3), value: 35, jokers: .jokerless),
    ]

    /// Six hands played, Joan is East. Never saves to disk.
    static var sample: GameStore {
        GameStore(game: Game(playerNames: sampleNames, events: sampleEvents), inProgress: true)
    }

    /// Four names filled in, nothing played yet.
    static var sampleFresh: GameStore {
        GameStore(game: Game(playerNames: sampleNames), inProgress: false)
    }

    /// Sample game plus the seventh hand from the tests, so Bev is out of pie.
    static var sampleBevBroke: GameStore {
        GameStore(game: Game(playerNames: sampleNames,
                             events: sampleEvents + [.win(winner: 2, source: .discard(from: 3), value: 25, jokers: .jokerless)]),
                  inProgress: true)
    }
}
