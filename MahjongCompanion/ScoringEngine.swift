import Foundation

// MARK: - Settings

/// Table rules that change how money moves.
nonisolated struct GameSettings: Equatable, Sendable, Codable {
    /// Most a player may be down (in cents). `nil` means no limit.
    var lossLimit: Int? = 500
    /// A win with no jokers doubles its base value.
    var jokerlessDoubles: Bool = true
    /// A discard thrown into the hot wall costs the thrower 4x base, others pay nothing.
    var hotWall: Bool = false

    init(lossLimit: Int? = 500, jokerlessDoubles: Bool = true, hotWall: Bool = false) {
        self.lossLimit = lossLimit
        self.jokerlessDoubles = jokerlessDoubles
        self.hotWall = hotWall
    }
}

// MARK: - Events

nonisolated enum JokerType: Hashable, Sendable, Codable {
    case withJokers
    case jokerless
    /// Singles and pairs hands never double, even when jokerless.
    case singlesAndPairs
}

nonisolated enum WinSource: Hashable, Sendable, Codable {
    /// Won on another player's discard (`from` is the thrower's seat index).
    case discard(from: Int)
    /// Self-picked, including swapping for a joker.
    case selfPick
}

/// One entry in the game log. `value` is the number printed on the card, in cents.
/// Players are seat indexes 0...3 (index 0 is the first East).
nonisolated enum GameEvent: Equatable, Sendable, Codable {
    case win(winner: Int, source: WinSource, value: Int, jokers: JokerType, thrownInHotWall: Bool = false)
    case wallGame
    case abandoned(caller: Int)
    case wrongTileNamed(by: Int, winner: Int, value: Int)
    case falseMahjong(by: Int, survivor: Int, value: Int)
    /// Pays 50 and does NOT end the hand.
    case wrongChallenge(by: Int, to: Int)
    /// Marks a player dead for the rest of the current hand. Does not end the hand,
    /// has no payment effect (a dead player still pays), and clears when the hand ends.
    case markedDead(player: Int)

    /// Whether this event finishes the current hand (and so moves East).
    var endsHand: Bool {
        switch self {
        case .wrongChallenge, .markedDead: false
        default: true
        }
    }
}

// MARK: - Results

/// One payment. `owed` is what the rules say; `paid` is what the loss limit allowed.
nonisolated struct Payment: Equatable, Sendable {
    let payer: Int
    let payee: Int
    let owed: Int
    let paid: Int
}

/// A settle-up transfer.
nonisolated struct Transfer: Equatable, Sendable {
    let from: Int
    let to: Int
    let amount: Int
}

/// Everything derived by replaying a game's log.
nonisolated struct GameState: Equatable, Sendable {
    static let playerCount = 4
    static let wrongChallengePenalty = 50

    private(set) var balances = [Int](repeating: 0, count: playerCount)
    private(set) var handsEnded = 0
    /// Players marked dead in the hand currently in progress.
    private(set) var dead: Set<Int> = []
    /// Payments made by each event, parallel to the event log.
    private(set) var payments: [[Payment]] = []

    /// Seat index of the current East.
    var east: Int { handsEnded % Self.playerCount }

    static func replay(_ events: [GameEvent], settings: GameSettings) -> GameState {
        var state = GameState()
        for event in events { state.apply(event, settings: settings) }
        return state
    }

    private mutating func apply(_ event: GameEvent, settings: GameSettings) {
        var made: [Payment] = []

        switch event {
        case let .win(winner, source, value, jokers, hotWall):
            let doubled = jokers == .jokerless && settings.jokerlessDoubles
            let base = value * (doubled ? 2 : 1)
            let others = (0..<Self.playerCount).filter { $0 != winner }
            switch source {
            case .selfPick:
                for p in others { charge(p, to: winner, base * 2, settings, &made) }
            case .discard(let thrower):
                guard thrower != winner else { break }
                if settings.hotWall && hotWall {
                    charge(thrower, to: winner, base * 4, settings, &made)
                } else {
                    for p in others { charge(p, to: winner, p == thrower ? base * 2 : base, settings, &made) }
                }
            }
        case .wallGame, .abandoned:
            break
        case let .wrongTileNamed(by, winner, value):
            charge(by, to: winner, value * 4, settings, &made)
        case let .falseMahjong(by, survivor, value):
            charge(by, to: survivor, value * 2, settings, &made)
        case let .wrongChallenge(by, to):
            charge(by, to: to, Self.wrongChallengePenalty, settings, &made)
        case .markedDead(let player):
            if isValid(player) { dead.insert(player) }
        }

        payments.append(made)
        if event.endsHand {
            handsEnded += 1
            dead.removeAll()
        }
    }

    private func isValid(_ seat: Int) -> Bool { (0..<Self.playerCount).contains(seat) }

    /// The most `seat` can still pay right now: `lossLimit + balance`, never below 0.
    /// `nil` means there is no limit (or the seat is invalid).
    func lossRoom(for seat: Int, settings: GameSettings) -> Int? {
        guard isValid(seat), let limit = settings.lossLimit else { return nil }
        return max(0, limit + balances[seat])
    }

    /// Moves money, capped at `lossLimit + payer's current balance`.
    /// Invalid seats, self-payments and non-positive amounts are ignored.
    private mutating func charge(_ payer: Int, to payee: Int, _ owed: Int,
                                 _ settings: GameSettings, _ made: inout [Payment]) {
        guard isValid(payer), isValid(payee), payer != payee, owed > 0 else { return }
        var paid = owed
        if let room = lossRoom(for: payer, settings: settings) {
            paid = min(owed, room)
        }
        balances[payer] -= paid
        balances[payee] += paid
        made.append(Payment(payer: payer, payee: payee, owed: owed, paid: paid))
    }
}

// MARK: - Game

/// A game is its settings plus an ordered event log. All state is derived by replay,
/// so undoing or editing an old event automatically recalculates everything after it.
nonisolated struct Game: Equatable, Sendable {
    var playerNames: [String]
    var settings: GameSettings
    private(set) var events: [GameEvent]

    init(playerNames: [String], settings: GameSettings = GameSettings(), events: [GameEvent] = []) {
        self.playerNames = playerNames
        self.settings = settings
        self.events = events
    }

    var state: GameState { GameState.replay(events, settings: settings) }
    var balances: [Int] { state.balances }
    var east: Int { state.east }
    var settleUp: [Transfer] { Game.settleUp(balances: balances) }

    mutating func append(_ event: GameEvent) { events.append(event) }

    /// Removes and returns the last event, or `nil` if the log is empty.
    @discardableResult
    mutating func undo() -> GameEvent? { events.popLast() }

    /// Replaces an earlier event. Returns false if `index` is out of range.
    @discardableResult
    mutating func replace(at index: Int, with event: GameEvent) -> Bool {
        guard events.indices.contains(index) else { return false }
        events[index] = event
        return true
    }

    /// Removes an earlier event. Returns false if `index` is out of range.
    @discardableResult
    mutating func remove(at index: Int) -> Bool {
        guard events.indices.contains(index) else { return false }
        events.remove(at: index)
        return true
    }

    /// Inserts an event into the log. Returns false if `index` is out of range.
    @discardableResult
    mutating func insert(_ event: GameEvent, at index: Int) -> Bool {
        guard index >= 0, index <= events.count else { return false }
        events.insert(event, at: index)
        return true
    }

    /// Repeatedly matches the largest debtor with the largest creditor.
    /// Ties go to the lowest seat index so results are deterministic.
    static func settleUp(balances: [Int]) -> [Transfer] {
        var remaining = balances
        var transfers: [Transfer] = []
        while true {
            guard let debtor = remaining.indices.min(by: { (remaining[$0], $0) < (remaining[$1], $1) }),
                  remaining[debtor] < 0,
                  let creditor = remaining.indices.max(by: { (remaining[$0], -$0) < (remaining[$1], -$1) }),
                  remaining[creditor] > 0
            else { break }
            let amount = min(-remaining[debtor], remaining[creditor])
            remaining[debtor] += amount
            remaining[creditor] -= amount
            transfers.append(Transfer(from: debtor, to: creditor, amount: amount))
        }
        return transfers
    }
}
