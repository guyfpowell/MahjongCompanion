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
    /// With five players, the one sitting out may bet on who wins.
    var sitterOutBets: Bool = true

    init(lossLimit: Int? = 500, jokerlessDoubles: Bool = true, hotWall: Bool = false,
         sitterOutBets: Bool = true) {
        self.lossLimit = lossLimit
        self.jokerlessDoubles = jokerlessDoubles
        self.hotWall = hotWall
        self.sitterOutBets = sitterOutBets
    }

    // Games saved before a rule existed don't have its key.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lossLimit = try c.decodeIfPresent(Int.self, forKey: .lossLimit)
        jokerlessDoubles = try c.decodeIfPresent(Bool.self, forKey: .jokerlessDoubles) ?? true
        hotWall = try c.decodeIfPresent(Bool.self, forKey: .hotWall) ?? false
        sitterOutBets = try c.decodeIfPresent(Bool.self, forKey: .sitterOutBets) ?? true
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
/// `isBet` marks money moving to or from the player sitting out, on a bet.
nonisolated struct Payment: Equatable, Sendable {
    let payer: Int
    let payee: Int
    let owed: Int
    let paid: Int
    var isBet = false
}

/// A settle-up transfer.
nonisolated struct Transfer: Equatable, Sendable {
    let from: Int
    let to: Int
    let amount: Int
}

/// Everything derived by replaying a game's log.
nonisolated struct GameState: Equatable, Sendable {
    /// The usual table. With five players one sits out each hand; with three, North is empty.
    static let minPlayers = 3
    static let playerCount = 4
    static let maxPlayers = 5
    static let wrongChallengePenalty = 50

    /// 4 or 5.
    let seats: Int
    private let setups: [HandSetupEntry]

    private(set) var balances: [Int]
    private(set) var handsEnded = 0
    /// Players marked dead in the hand currently in progress.
    private(set) var dead: Set<Int> = []
    /// Payments made by each event, parallel to the event log.
    private(set) var payments: [[Payment]] = []

    init(seats: Int = GameState.playerCount, setups: [HandSetupEntry] = []) {
        self.seats = (Self.minPlayers...Self.maxPlayers).contains(seats) ? seats : Self.playerCount
        self.setups = setups
        self.balances = [Int](repeating: 0, count: self.seats)
    }

    /// Seat index of the current East.
    var east: Int { handsEnded % seats }

    /// Who sits out the hand in progress. Always `nil` with four players.
    /// By default it is the seat just before East, so it moves on one seat each hand.
    var sitter: Int? { sitter(inHand: handsEnded) }

    func sitter(inHand hand: Int) -> Int? {
        guard seats == Self.maxPlayers else { return nil }
        let eastThen = hand % seats
        if let chosen = setups.last(where: { $0.hand == hand })?.sitter,
           (0..<seats).contains(chosen), chosen != eastThen {
            return chosen
        }
        return (eastThen + seats - 1) % seats
    }

    /// The seat the sitter-out bet on in the hand in progress, if any.
    var bet: Int? { bet(inHand: handsEnded) }

    func bet(inHand hand: Int) -> Int? {
        guard let sitter = sitter(inHand: hand),
              let pick = setups.last(where: { $0.hand == hand })?.bet,
              (0..<seats).contains(pick), pick != sitter else { return nil }
        return pick
    }

    /// Whether the sitter-out has answered "Betting on?" this hand, with a player or with "No bet".
    var betDecided: Bool { setups.last(where: { $0.hand == handsEnded })?.bet != nil }

    /// Everyone playing the hand in progress, in seat order.
    var seated: [Int] { (0..<seats).filter { $0 != sitter } }

    static func replay(_ events: [GameEvent], settings: GameSettings, seats: Int = GameState.playerCount,
                       setups: [HandSetupEntry] = []) -> GameState {
        var state = GameState(seats: seats, setups: setups)
        for event in events { state.apply(event, settings: settings) }
        return state
    }

    private mutating func apply(_ event: GameEvent, settings: GameSettings) {
        var made: [Payment] = []
        let sitter = self.sitter

        switch event {
        case let .win(winner, source, value, jokers, hotWall):
            let doubled = jokers == .jokerless && settings.jokerlessDoubles
            let base = value * (doubled ? 2 : 1)
            let others = seated.filter { $0 != winner }
            var selfPicked = false
            switch source {
            case .selfPick:
                selfPicked = true
                for p in others { charge(p, to: winner, base * 2, settings, &made) }
            case .discard(let thrower):
                guard thrower != winner else { break }
                if settings.hotWall && hotWall {
                    charge(thrower, to: winner, base * 4, settings, &made)
                } else {
                    for p in others { charge(p, to: winner, p == thrower ? base * 2 : base, settings, &made) }
                }
            }
            let toWinner = made
            settleBet(sitter: sitter, winner: winner, base: base, selfPicked: selfPicked,
                      settings: settings, winnerPayments: toWinner, &made)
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

    /// The sitter-out's bet, settled once a hand is won.
    /// - Their pick won: everyone who paid the winner pays the sitter-out the same.
    /// - Their pick lost: the sitter-out pays the winner one base amount (double if the winner
    ///   picked their own tile).
    /// With no bet, or if the sitter-out can't bet, nothing moves.
    private mutating func settleBet(sitter: Int?, winner: Int, base: Int, selfPicked: Bool,
                                    settings: GameSettings, winnerPayments: [Payment],
                                    _ made: inout [Payment]) {
        guard settings.sitterOutBets, let sitter, sitter != winner,
              let pick = bet else { return }
        if pick == winner {
            for payment in winnerPayments where payment.payee == winner {
                charge(payment.payer, to: sitter, payment.paid, settings, &made, isBet: true)
            }
        } else {
            charge(sitter, to: winner, base * (selfPicked ? 2 : 1), settings, &made, isBet: true)
        }
    }

    private func isValid(_ seat: Int) -> Bool { (0..<seats).contains(seat) }

    /// The most `seat` can still pay right now: `lossLimit + balance`, never below 0.
    /// `nil` means there is no limit (or the seat is invalid).
    func lossRoom(for seat: Int, settings: GameSettings) -> Int? {
        guard isValid(seat), let limit = settings.lossLimit else { return nil }
        return max(0, limit + balances[seat])
    }

    /// Moves money, capped at `lossLimit + payer's current balance`.
    /// Invalid seats, self-payments and non-positive amounts are ignored.
    private mutating func charge(_ payer: Int, to payee: Int, _ owed: Int,
                                 _ settings: GameSettings, _ made: inout [Payment],
                                 isBet: Bool = false) {
        guard isValid(payer), isValid(payee), payer != payee, owed > 0 else { return }
        var paid = owed
        if let room = lossRoom(for: payer, settings: settings) {
            paid = min(owed, room)
        }
        balances[payer] -= paid
        balances[payee] += paid
        made.append(Payment(payer: payer, payee: payee, owed: owed, paid: paid, isBet: isBet))
    }
}

// MARK: - Game

/// A game is its settings plus an ordered event log. All state is derived by replay,
/// so undoing or editing an old event automatically recalculates everything after it.
nonisolated struct Game: Equatable, Sendable {
    var playerNames: [String]
    var settings: GameSettings
    private(set) var events: [GameEvent]
    /// Who sat out, and who they bet on, in hands where that was set.
    private(set) var handSetups: [HandSetupEntry]

    init(playerNames: [String], settings: GameSettings = GameSettings(), events: [GameEvent] = [],
         handSetups: [HandSetupEntry] = []) {
        self.playerNames = playerNames
        self.settings = settings
        self.events = events
        self.handSetups = handSetups
    }

    /// 3, 4 or 5.
    var seats: Int {
        (GameState.minPlayers...GameState.maxPlayers).contains(playerNames.count) ? playerNames.count : GameState.playerCount
    }

    var state: GameState {
        GameState.replay(events, settings: settings, seats: seats, setups: handSetups)
    }
    var balances: [Int] { state.balances }
    var east: Int { state.east }
    var settleUp: [Transfer] { Game.settleUp(balances: balances) }

    mutating func append(_ event: GameEvent) { events.append(event) }

    /// Removes and returns the last event, or `nil` if the log is empty.
    @discardableResult
    mutating func undo() -> GameEvent? {
        let last = events.popLast()
        // Choices for hands that haven't started again are forgotten.
        let current = state.handsEnded
        handSetups.removeAll { $0.hand > current }
        return last
    }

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

    // MARK: Sitting out and betting

    /// Sets who sits out `hand` (zero-based). Ignored with four players.
    mutating func setSitter(_ seat: Int?, inHand hand: Int) {
        guard seats == GameState.maxPlayers else { return }
        update(hand) { entry in
            entry.sitter = seat
            // A bet on someone who now sits out is dropped.
            if entry.bet == seat { entry.bet = nil }
        }
    }

    /// Sets who the sitter-out bets on in `hand`. `nil` is no bet.
    mutating func setBet(_ seat: Int?, inHand hand: Int) {
        guard seats == GameState.maxPlayers else { return }
        update(hand) { $0.bet = seat }
    }

    private mutating func update(_ hand: Int, _ change: (inout HandSetupEntry) -> Void) {
        var entry = handSetups.first { $0.hand == hand } ?? HandSetupEntry(hand: hand, sitter: nil, bet: nil)
        change(&entry)
        handSetups.removeAll { $0.hand == hand }
        if entry.sitter != nil || entry.bet != nil { handSetups.append(entry) }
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
