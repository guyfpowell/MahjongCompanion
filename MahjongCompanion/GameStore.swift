import Foundation
import Observation

/// What goes in the save file.
nonisolated struct SavedGame: Codable, Equatable {
    var playerNames: [String]
    var settings: GameSettings
    var events: [GameEvent]
    var inProgress: Bool
    /// The last custom pie amount in dollars, and whether Other is the selected tile.
    /// Optional so games saved before Other existed still load.
    var customLimitDollars: Int?
    var otherLimitSelected: Bool?
}

/// The tile artwork shown beside a line in "Tonight's hands".
enum HandArt: Equatable {
    case wind(Wind)
    case oneDot, dragonRed, dragonGreen, dragonWhite
}

/// One line in "Tonight's hands".
struct HandRow: Identifiable {
    /// Index of the event in the log.
    let id: Int
    let handNumber: Int
    let title: String
    let detail: String?
    /// What changed hands, if anything.
    let amount: Int?
    let art: HandArt
    /// Only wins can be reopened and corrected.
    let isWin: Bool
    let event: GameEvent
}

/// One line in the standings on the settle-up screen.
struct Standing: Identifiable {
    let id: Int
    let name: String
    let wins: Int
    let balance: Int
}

/// How a player's pie is drawn under their balance.
enum PieStatus: Equatable {
    /// No loss limit, so no sticks.
    case unlimited
    /// The hand is dead; they still pay.
    case dead
    /// Up to five sticks, each a fifth of the limit (rounded up). `isLow` is the last stick:
    /// a fifth of the limit or less is left. `count` 0 means out of pie.
    case sticks(count: Int, left: Int, isLow: Bool)
}

/// What to say about a problem before it is recorded.
struct Ruling: Equatable {
    var headline: String
    /// The amount to show big, if money changes hands.
    var amount: Int?
    var note: String
}

/// Who came out ahead tonight.
enum NightResult: Equatable {
    case winner(seat: Int, amount: Int)
    case honoursEven(amount: Int)
    case allSquare
}

/// Holds the game and everything the screens need to show it.
/// All scoring comes from the engine (`Game` / `GameState`); this only formats it and saves it.
@Observable
final class GameStore {
    private(set) var game: Game
    private(set) var inProgress: Bool
    /// Replayed from the log after every change.
    private(set) var state: GameState
    /// How the Setup pie row is set: which tile, and the remembered custom amount.
    private(set) var limitChoice: LossLimitChoice

    @ObservationIgnored private let fileURL: URL?

    // MARK: Setup

    static let emptyNames = ["", "", "", ""]

    static var defaultFileURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("MahjongCompanion", isDirectory: true)
            .appendingPathComponent("game.json")
    }

    /// Loads the saved game from `fileURL` if there is one. Pass `nil` to never touch disk (previews).
    init(fileURL: URL? = GameStore.defaultFileURL) {
        self.fileURL = fileURL
        let saved = fileURL.flatMap(Self.load)
        let names = saved?.playerNames.count == GameState.playerCount ? saved?.playerNames : nil
        let loaded = Game(playerNames: names ?? Self.emptyNames,
                          settings: saved?.settings ?? GameSettings(),
                          events: saved?.events ?? [])
        game = loaded
        state = loaded.state
        inProgress = (names != nil) && (saved?.inProgress ?? false)
        limitChoice = LossLimitChoice(limit: loaded.settings.lossLimit,
                                      otherSelected: saved?.otherLimitSelected,
                                      customDollars: saved?.customLimitDollars)
    }

    /// For previews and tests: start from a ready-made game.
    init(game: Game, inProgress: Bool, fileURL: URL? = nil) {
        self.fileURL = fileURL
        self.game = game
        self.state = game.state
        self.inProgress = inProgress
        self.limitChoice = LossLimitChoice(limit: game.settings.lossLimit)
    }

    // MARK: Changing the game

    /// `limitChoice` is the Setup pie row; its limit replaces `settings.lossLimit`.
    func startPlaying(names: [String], settings: GameSettings, limitChoice: LossLimitChoice? = nil) {
        let choice = limitChoice ?? LossLimitChoice(limit: settings.lossLimit)
        var rules = settings
        rules.lossLimit = choice.limit
        self.limitChoice = choice
        game = Game(playerNames: names, settings: rules)
        inProgress = true
        didChange()
    }

    func record(_ event: GameEvent) {
        game.append(event)
        didChange()
    }

    func replaceEvent(at index: Int, with event: GameEvent) {
        game.replace(at: index, with: event)
        didChange()
    }

    func undo() {
        game.undo()
        didChange()
    }

    /// Same players and rules, empty log.
    func newNight() {
        game = Game(playerNames: game.playerNames, settings: game.settings)
        didChange()
    }

    private func didChange() {
        state = game.state
        save()
    }

    // MARK: Saving

    private func save() {
        guard let fileURL else { return }
        let saved = SavedGame(playerNames: game.playerNames, settings: game.settings,
                              events: game.events, inProgress: inProgress,
                              customLimitDollars: limitChoice.customDollars,
                              otherLimitSelected: limitChoice.otherSelected)
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: fileURL, options: .atomic)
        } catch {
            print("Could not save the game: \(error)")
        }
    }

    private nonisolated static func load(_ url: URL) -> SavedGame? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SavedGame.self, from: data)
    }

    // MARK: Players

    var settings: GameSettings { game.settings }
    var names: [String] { game.playerNames }
    var east: Int { state.east }
    var handNumber: Int { state.handsEnded + 1 }
    var canUndo: Bool { !game.events.isEmpty }

    func name(_ seat: Int) -> String {
        game.playerNames.indices.contains(seat) ? game.playerNames[seat] : "Player \(seat + 1)"
    }

    /// Everyone except `seat`, in seat order.
    func others(than seat: Int) -> [Int] {
        (0..<GameState.playerCount).filter { $0 != seat }
    }

    func balance(_ seat: Int) -> Int {
        state.balances.indices.contains(seat) ? state.balances[seat] : 0
    }

    /// The wind a seat holds now. It moves round as East moves.
    func wind(of seat: Int) -> Wind { Wind(seat: seat, east: east) }

    // MARK: Pie

    /// Low on pie: a fifth of the limit or less is left. Never true with no limit.
    static func isLowOnPie(room: Int, limit: Int) -> Bool { room * 5 <= limit }

    func isLowOnPie(_ seat: Int) -> Bool {
        guard let limit = settings.lossLimit,
              let room = state.lossRoom(for: seat, settings: settings) else { return false }
        return Self.isLowOnPie(room: room, limit: limit)
    }

    /// How a player's pie is drawn. Out of pie beats dead, since a player with nothing left pays nothing.
    func pie(for seat: Int) -> PieStatus {
        guard let limit = settings.lossLimit, limit > 0,
              let room = state.lossRoom(for: seat, settings: settings) else {
            return state.dead.contains(seat) ? .dead : .unlimited
        }
        if room > 0, state.dead.contains(seat) { return .dead }
        // Each stick is a fifth of the limit, rounded up; winnings can't add more than five.
        let sticks = min(5, (room * 5 + limit - 1) / limit)
        return .sticks(count: sticks, left: room, isLow: Self.isLowOnPie(room: room, limit: limit))
    }

    /// One spoken line for a player's tile: name, balance, pie, who deals, dead hand.
    func accessibilityLabel(forTile seat: Int) -> String {
        var parts = [name(seat), Money.spoken(balance(seat))]
        switch pie(for: seat) {
        case .unlimited: break
        case .dead: parts.append("hand is dead, still pays")
        case let .sticks(count, left, isLow):
            if count == 0 {
                parts.append("out of pie")
            } else {
                parts.append("\(Money.plain(left)) of pie left" + (isLow ? ", running low" : ""))
            }
        }
        if state.dead.contains(seat), case .sticks = pie(for: seat) { parts.append("hand is dead") }
        parts.append(seat == east ? "East, deals" : wind(of: seat).name)
        return parts.joined(separator: ", ")
    }

    // MARK: Previewing a result

    /// What the engine would pay if `event` were added (or, with `index`, replaced into the log).
    func payments(for event: GameEvent, replacing index: Int? = nil) -> [Payment] {
        var copy = game
        if let index {
            guard copy.replace(at: index, with: event) else { return [] }
            return copy.state.payments[index]
        }
        copy.append(event)
        return copy.state.payments.last ?? []
    }

    func isCapped(_ payment: Payment) -> Bool { payment.paid < payment.owed }

    /// Total actually paid.
    func total(of payments: [Payment]) -> Int { payments.reduce(0) { $0 + $1.paid } }

    /// "Linda pays", for the column heading over an amount.
    func payerHeading(_ p: Payment) -> String { "\(name(p.payer)) pays" }

    /// Plain-words ruling shown before the player confirms a problem.
    func ruling(for event: GameEvent) -> Ruling {
        let ending = event.endsHand ? "Then deal again." : "Play carries on."
        switch event {
        case .markedDead(let seat):
            return Ruling(headline: "\(name(seat)) is dead", amount: nil,
                          note: "\(name(seat)) still pays if someone wins. \(ending)")
        case .abandoned:
            return Ruling(headline: "Hand abandoned", amount: nil, note: "Nobody pays. \(ending)")
        default:
            let made = payments(for: event)
            guard let first = made.first else {
                return Ruling(headline: "Nothing to pay", amount: nil, note: ending)
            }
            var note = ending
            if isCapped(first) {
                note = "That\u{2019}s all the pie \(name(first.payer)) has left, out of \(Money.plain(first.owed)) owed. \(ending)"
            }
            return Ruling(headline: "\(name(first.payer)) pays \(name(first.payee))",
                          amount: total(of: made), note: note)
        }
    }

    // MARK: Describing events

    private func jokersPhrase(_ jokers: JokerType) -> String? {
        switch jokers {
        case .withJokers: nil
        case .jokerless: "no jokers"
        case .singlesAndPairs: "singles and pairs"
        }
    }

    /// The ledger wording for an event: a headline and a line of detail.
    private func words(for event: GameEvent) -> (title: String, detail: String?) {
        switch event {
        case let .win(winner, source, value, jokers, hotWall):
            var parts = ["\(value) hand"]
            switch source {
            case .selfPick: parts.append("picked it")
            case .discard(let thrower):
                parts.append("\(name(thrower)) threw it")
                if hotWall, settings.hotWall { parts.append("hot wall") }
            }
            if let phrase = jokersPhrase(jokers) { parts.append(phrase) }
            return ("\(name(winner)) won", parts.joined(separator: ", "))
        case .wallGame:
            return ("Nobody won", "No one pays")
        case .abandoned(let caller):
            return ("Hand abandoned", "\(name(caller)) called mahjong by mistake, no one pays")
        case let .wrongTileNamed(by, winner, _):
            return ("\(name(by)) named the wrong tile", "\(name(winner)) called mahjong on it")
        case let .falseMahjong(by, survivor, _):
            return ("\(name(by)) called mahjong by mistake", "\(name(survivor)) had the only hand left")
        case let .wrongChallenge(by, to):
            return ("\(name(by)) wrongly called a hand dead", "\(name(to))\u{2019}s hand was fine")
        case .markedDead(let seat):
            return ("\(name(seat)) is dead", "Still pays if someone wins")
        }
    }

    func title(for event: GameEvent) -> String { words(for: event).title }

    /// The latest event in a few words, e.g. "Priya won, $2.80". `nil` if no hands yet.
    var lastResult: String? {
        guard let last = game.events.last else { return nil }
        if case .win(let winner, _, _, _, _) = last {
            let collected = state.payments.last.map(total(of:)) ?? 0
            return "\(name(winner)) won, \(Money.plain(collected))"
        }
        return title(for: last)
    }

    /// How many wins are in the log. Goes up when a win is recorded (not when one is corrected).
    var winTotal: Int {
        game.events.filter { if case .win = $0 { true } else { false } }.count
    }

    // MARK: Hands list

    private func art(for event: GameEvent, handNumber: Int) -> HandArt {
        switch event {
        case .win(let winner, _, _, _, _):
            // The winner's wind in the hand they won.
            return .wind(Wind(seat: winner, east: (handNumber - 1) % GameState.playerCount))
        case .wrongTileNamed: return .oneDot
        case .abandoned, .falseMahjong: return .dragonRed
        case .wrongChallenge: return .dragonGreen
        case .wallGame, .markedDead: return .dragonWhite
        }
    }

    /// Newest first. Each row knows which hand it belongs to.
    var handRows: [HandRow] {
        var rows: [HandRow] = []
        var hand = 1
        for (index, event) in game.events.enumerated() {
            let made = state.payments.indices.contains(index) ? state.payments[index] : []
            let paid = total(of: made)
            let wording = words(for: event)
            var isWin = false
            if case .win = event { isWin = true }
            rows.append(HandRow(id: index, handNumber: hand, title: wording.title, detail: wording.detail,
                                amount: paid > 0 ? paid : nil, art: art(for: event, handNumber: hand),
                                isWin: isWin, event: event))
            if event.endsHand { hand += 1 }
        }
        return rows.reversed()
    }

    // MARK: Settle up

    var transfers: [Transfer] { game.settleUp }

    func winCount(for seat: Int) -> Int {
        game.events.filter { event in
            if case .win(let winner, _, _, _, _) = event { return winner == seat }
            return false
        }.count
    }

    /// Best balance first; seat order breaks ties.
    var standings: [Standing] {
        (0..<GameState.playerCount)
            .map { Standing(id: $0, name: name($0), wins: winCount(for: $0), balance: balance($0)) }
            .sorted { ($0.balance, -$0.id) > ($1.balance, -$1.id) }
    }

    /// Who took the night: one clear leader, a tie at the top, or nobody ahead.
    var nightResult: NightResult {
        let balances = (0..<GameState.playerCount).map(balance)
        guard let top = balances.max(), top > 0 else { return .allSquare }
        let leaders = balances.indices.filter { balances[$0] == top }
        return leaders.count == 1 ? .winner(seat: leaders[0], amount: top) : .honoursEven(amount: top)
    }

    func transferText(_ t: Transfer) -> String {
        "\(name(t.from)) pays \(name(t.to)) \(Money.plain(t.amount))"
    }

    var shareText: String {
        var lines = ["Mahjong night"]
        let pays = transfers.map(transferText)
        lines.append(contentsOf: pays.isEmpty ? ["All square."] : pays)
        lines.append("")
        lines.append("Standings")
        for s in standings {
            lines.append("\(s.name) \(Money.signed(s.balance)), \(s.wins) \(s.wins == 1 ? "win" : "wins")")
        }
        return lines.joined(separator: "\n")
    }
}
