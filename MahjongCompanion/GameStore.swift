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
    /// The sitter-out's bet on this hand, on its own line.
    var bet: String? = nil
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
///
/// `game` is always the line-up being played now. The session it belongs to, and every other
/// session, live in `library`, which is saved as one versioned JSON file.
@Observable
final class GameStore {
    private(set) var game: Game
    /// Whether the current line-up has been dealt (Take your seats is done).
    private(set) var inProgress: Bool
    /// Replayed from the log after every change.
    private(set) var state: GameState
    /// How the Setup pie row is set: which tile, and the remembered custom amount.
    private(set) var limitChoice: LossLimitChoice
    /// Every session, and which one is running.
    var library: Library
    /// Ids of the current line-up's players, in seat order.
    private(set) var playerIDs: [UUID]
    private(set) var lineUpID: UUID

    @ObservationIgnored private let fileURL: URL?
    /// The clock. Tests replace it.
    @ObservationIgnored var now: () -> Date
    /// Called once, when a session's third hand is recorded.
    @ObservationIgnored var onThirdHand: ((Session) -> Void)?

    // MARK: Setup

    nonisolated static let emptyNames = ["", "", "", ""]

    static var defaultFileURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("MahjongCompanion", isDirectory: true)
            .appendingPathComponent("library.json")
    }

    /// Loads the saved library from `fileURL` if there is one. Pass `nil` to never touch disk (previews).
    /// A game saved by the first version (`game.json`) loads as one session with one line-up.
    init(fileURL: URL? = GameStore.defaultFileURL, now: @escaping () -> Date = Date.init) {
        self.fileURL = fileURL
        self.now = now
        let loaded = fileURL.flatMap(Self.loadLibrary) ?? Library()
        library = loaded
        let lineUp = loaded.currentSession?.lineUps.last ?? Self.template(from: loaded)
        game = lineUp.game
        state = lineUp.game.state
        playerIDs = lineUp.players.map(\.id)
        lineUpID = lineUp.id
        inProgress = loaded.currentSession != nil && lineUp.started
        limitChoice = LossLimitChoice(limit: lineUp.settings.lossLimit,
                                      otherSelected: lineUp.otherLimitSelected,
                                      customDollars: lineUp.customLimitDollars)
    }

    /// For previews and tests: start from a ready-made game, as one running session.
    init(game: Game, inProgress: Bool, fileURL: URL? = nil, now: @escaping () -> Date = Date.init) {
        self.fileURL = fileURL
        self.now = now
        self.game = game
        self.state = game.state
        self.inProgress = inProgress
        self.limitChoice = LossLimitChoice(limit: game.settings.lossLimit)
        let players = game.playerNames.map { Player(name: $0) }
        let lineUp = LineUp(players: players, settings: game.settings, events: game.events,
                            handSetups: game.handSetups.isEmpty ? nil : game.handSetups, started: inProgress)
        let started = now()
        let session = Session(startedAt: started, firstHandAt: game.events.isEmpty ? nil : started,
                              lineUps: [lineUp])
        self.library = Library(sessions: [session], currentSessionID: session.id)
        self.playerIDs = players.map(\.id)
        self.lineUpID = lineUp.id
    }

    /// A blank line-up that carries over the rules from the most recent session.
    static func template(from library: Library) -> LineUp {
        let last = library.sessions.last?.lineUps.last
        return LineUp(players: emptyNames.map { Player(name: $0) },
                      settings: library.houseRules ?? last?.settings ?? GameSettings(),
                      customLimitDollars: last?.customLimitDollars,
                      otherLimitSelected: last?.otherLimitSelected)
    }

    func load(_ lineUp: LineUp) {
        game = lineUp.game
        state = game.state
        playerIDs = lineUp.players.map(\.id)
        lineUpID = lineUp.id
        inProgress = lineUp.started
        limitChoice = LossLimitChoice(limit: lineUp.settings.lossLimit,
                                      otherSelected: lineUp.otherLimitSelected,
                                      customDollars: lineUp.customLimitDollars)
    }

    // MARK: Sessions

    var sessionIndex: Int? {
        guard let id = library.currentSessionID else { return nil }
        return library.sessions.firstIndex { $0.id == id && $0.isRunning }
    }

    /// The session being played, if there is one.
    var session: Session? { sessionIndex.map { library.sessions[$0] } }

    var hasRunningSession: Bool { sessionIndex != nil }

    enum Screen { case home, setup, table }

    /// Home when nothing is running, else Take your seats or the table.
    var screen: Screen {
        guard hasRunningSession else { return .home }
        return inProgress ? .table : .setup
    }

    /// Opens a session with a blank line-up, ready for Take your seats.
    func startSession() {
        discardEmptySessions()
        let lineUp = Self.template(from: library)
        let session = Session(startedAt: now(), lineUps: [lineUp])
        library.sessions.append(session)
        library.currentSessionID = session.id
        load(lineUp)
        save()
    }

    /// Leaves Take your seats on a session with no hands: the session is dropped and Home shows.
    func cancelEmptySession() {
        guard let i = sessionIndex, library.sessions[i].handsPlayed == 0 else { return }
        library.sessions.remove(at: i)
        library.currentSessionID = nil
        load(Self.template(from: library))
        save()
    }

    /// Same session, back to Take your seats with the current names filled in. Starts a new line-up.
    func changePlayers() {
        guard let i = sessionIndex else { return }
        syncCurrent()
        let previous = library.sessions[i].lineUps.last ?? Self.template(from: library)
        let next = LineUp(players: previous.players, settings: previous.settings,
                          customLimitDollars: previous.customLimitDollars,
                          otherLimitSelected: previous.otherLimitSelected)
        library.sessions[i].lineUps.append(next)
        load(next)
        save()
    }

    /// Whether Take your seats came from "Change players", so there is a table to go back to.
    var canReturnToPreviousLineUp: Bool {
        guard let session, !inProgress, session.lineUps.count > 1 else { return false }
        return session.lineUps[session.lineUps.count - 2].started
    }

    /// Cancels "Change players": the empty new line-up goes and the old table comes back.
    func returnToPreviousLineUp() {
        guard canReturnToPreviousLineUp, let i = sessionIndex else { return }
        library.sessions[i].lineUps.removeLast()
        if let previous = library.sessions[i].lineUps.last { load(previous) }
        save()
    }

    /// Marks the session ended and goes Home. A session with no hands is not kept.
    func endSession() {
        guard let i = sessionIndex else { return }
        syncCurrent()
        library.sessions[i].lineUps.removeAll { $0.events.isEmpty }
        if library.sessions[i].lineUps.isEmpty {
            library.sessions.remove(at: i)
        } else {
            library.sessions[i].endedAt = now()
        }
        library.currentSessionID = nil
        load(Self.template(from: library))
        save()
    }

    /// Deletes every session and starts again from Home.
    func resetEverything() {
        library = Library()
        load(Self.template(from: library))
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }

    private func discardEmptySessions() {
        library.sessions.removeAll { $0.isRunning && $0.handsPlayed == 0 }
        library.currentSessionID = nil
    }

    /// When recording stops, once the first hand is down.
    var sessionEndsAt: Date? { session?.expiresAt }

    /// Twenty-four hours have passed since the session's first hand.
    func sessionIsOver(at date: Date? = nil) -> Bool {
        session?.hasExpired(at: date ?? now()) ?? false
    }

    // MARK: Changing the game

    /// `limitChoice` is the Setup pie row; its limit replaces `settings.lossLimit`.
    /// `players` carry their ids (from the crew or the line-up before); without them each name
    /// that matches the seat's earlier name keeps its id and the rest are new.
    func startPlaying(names: [String], settings: GameSettings, limitChoice: LossLimitChoice? = nil,
                      players: [Player]? = nil) {
        let choice = limitChoice ?? LossLimitChoice(limit: settings.lossLimit)
        var rules = settings
        rules.lossLimit = choice.limit
        let seated = players ?? makePlayers(names: names)
        if library.houseRules != rules {
            library.houseRules = rules
            library.houseRulesChangedAt = now()
        }

        if sessionIndex == nil { startSession() }
        guard let i = sessionIndex else { return }
        self.limitChoice = choice
        game = Game(playerNames: seated.map(\.name), settings: rules)
        playerIDs = seated.map(\.id)
        inProgress = true
        // Reuse this line-up's slot in the session.
        if !library.sessions[i].lineUps.contains(where: { $0.id == lineUpID }) {
            library.sessions[i].lineUps.append(LineUp(id: lineUpID, players: seated))
        }
        didChange()
    }

    /// Players for these names: a seat whose name is unchanged keeps its player id.
    func makePlayers(names: [String]) -> [Player] {
        names.enumerated().map { index, name in
            if game.playerNames.indices.contains(index), playerIDs.indices.contains(index),
               game.playerNames[index] == name {
                return Player(id: playerIDs[index], name: name)
            }
            return Player(name: name)
        }
    }

    func record(_ event: GameEvent) {
        guard !sessionIsOver() else { return }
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
        syncCurrent()
        let thirdHand = stampHand()
        save()
        if let thirdHand { onThirdHand?(thirdHand) }
    }

    /// Writes the line-up being played back into its session.
    private func syncCurrent() {
        guard let i = sessionIndex,
              let j = library.sessions[i].lineUps.firstIndex(where: { $0.id == lineUpID }) else { return }
        var lineUp = library.sessions[i].lineUps[j]
        lineUp.players = zip(playerIDs, game.playerNames).map { Player(id: $0, name: $1) }
        lineUp.settings = game.settings
        lineUp.events = game.events
        lineUp.handSetups = game.handSetups.isEmpty ? nil : game.handSetups
        lineUp.started = inProgress
        lineUp.customLimitDollars = limitChoice.customDollars
        lineUp.otherLimitSelected = limitChoice.otherSelected
        library.sessions[i].lineUps[j] = lineUp
    }

    /// Notes the first hand's time, and returns the session when its third hand has just been recorded.
    private func stampHand() -> Session? {
        guard let i = sessionIndex else { return nil }
        if library.sessions[i].firstHandAt == nil, library.sessions[i].handsPlayed > 0 {
            library.sessions[i].firstHandAt = now()
        }
        let session = library.sessions[i]
        if session.handsPlayed >= Self.handsToCount, session.countedAsFree != true {
            library.sessions[i].countedAsFree = true
            return library.sessions[i]
        }
        return nil
    }

    /// A session counts against the free allowance once this many hands are recorded.
    static let handsToCount = 3

    // MARK: Saving

    /// Saves after a change made to `library` outside this file (crew, payments).
    func commitLibrary() { save() }

    private func save() {
        if let i = sessionIndex { library.sessions[i].modifiedAt = now() }
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Library.makeEncoder().encode(library).write(to: fileURL, options: .atomic)
        } catch {
            print("Could not save the game: \(error)")
        }
    }

    /// Reads the library, or the first version's `game.json` beside it.
    private nonisolated static func loadLibrary(_ url: URL) -> Library? {
        func read(_ url: URL) -> Library? {
            guard let data = try? Data(contentsOf: url) else { return nil }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? Date()
            return Library.decode(data, modified: modified)
        }
        if FileManager.default.fileExists(atPath: url.path) { return read(url) }
        let old = url.deletingLastPathComponent().appendingPathComponent("game.json")
        return read(old)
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

    /// 4 or 5 players at this table.
    var seats: Int { state.seats }

    /// Who sits out this hand, with five players.
    var sitter: Int? { state.sitter }

    /// The seat the sitter-out is betting on this hand, if any.
    var bet: Int? { state.bet }

    /// Everyone playing this hand, in seat order.
    var seated: [Int] { state.seated }

    /// Whether the sitter-out can bet at this table.
    var sitterCanBet: Bool { sitter != nil && settings.sitterOutBets }

    /// Everyone playing this hand except `seat`, in seat order.
    func others(than seat: Int) -> [Int] {
        seated.filter { $0 != seat }
    }

    /// Swaps who sits out this hand. East always plays.
    func setSitter(_ seat: Int) {
        guard seats == GameState.maxPlayers, seat != east else { return }
        game.setSitter(seat, inHand: state.handsEnded)
        didChange()
    }

    /// Who the sitter-out bets on this hand. `nil` clears the answer.
    func setBet(_ seat: Int?) {
        game.setBet(seat, inHand: state.handsEnded)
        didChange()
    }

    /// "No bet" this hand.
    func placeNoBet() { setBet(HandSetupEntry.noBet) }

    /// Whether the sitter-out has answered "Betting on?" this hand.
    var betDecided: Bool { state.betDecided }

    /// The seat holding `wind` this hand.
    func seat(holding wind: Wind) -> Int {
        let order = (0..<seats).map { (east + $0) % seats }.filter { $0 != sitter }
        return order[min(wind.rawValue, order.count - 1)]
    }

    /// Which hand (zero-based) the event at `index` belongs to.
    func hand(ofEventAt index: Int) -> Int {
        game.events.prefix(index).filter(\.endsHand).count
    }

    func balance(_ seat: Int) -> Int {
        state.balances.indices.contains(seat) ? state.balances[seat] : 0
    }

    /// The wind a seat holds now. It moves round as East moves; whoever sits out holds none.
    func wind(of seat: Int) -> Wind { wind(of: seat, inHand: state.handsEnded) }

    /// The wind `seat` held in `hand` (zero-based).
    func wind(of seat: Int, inHand hand: Int) -> Wind {
        let sitter = state.sitter(inHand: hand)
        var index = 0
        var current = hand % seats
        while current != seat, index < seats {
            if current != sitter { index += 1 }
            current = (current + 1) % seats
        }
        return Wind(rawValue: min(index, Wind.allCases.count - 1)) ?? .east
    }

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

    /// Total actually paid, not counting the sitter-out's bet, which has its own line.
    func total(of payments: [Payment]) -> Int { payments.filter { !$0.isBet }.reduce(0) { $0 + $1.paid } }

    /// The sitter-out's bet in hand `hand` (zero-based), as one line: "Dana collects $1.60" or
    /// "Dana pays $0.50". `nil` when no bet money moved.
    func betLine(_ payments: [Payment], inHand hand: Int) -> String? {
        guard let sitter = state.sitter(inHand: hand) else { return nil }
        let net = payments.filter(\.isBet).reduce(0) { total, p in
            p.payee == sitter ? total + p.paid : p.payer == sitter ? total - p.paid : total
        }
        guard net != 0 else { return nil }
        let who = "\(name(sitter)), sitting out,"
        return net > 0 ? "\(who) collects \(Money.plain(net))" : "\(who) pays \(Money.plain(-net))"
    }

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
            return Ruling(headline: "Game abandoned", amount: nil, note: "Nobody pays. \(ending)")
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
            case .selfPick: parts.append("self-picked")
            case .discard(let thrower):
                parts.append("\(name(thrower)) threw it")
                if hotWall, settings.hotWall { parts.append("hot wall") }
            }
            if let phrase = jokersPhrase(jokers) { parts.append(phrase) }
            return ("\(name(winner)) won", parts.joined(separator: ", "))
        case .wallGame:
            return ("Wall game", "No one pays")
        case .abandoned(let caller):
            return ("Game abandoned", "\(name(caller)) called mahjong by mistake, no one pays")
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
            return .wind(wind(of: winner, inHand: handNumber - 1))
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
                                isWin: isWin, event: event, bet: betLine(made, inHand: hand - 1)))
            if event.endsHand { hand += 1 }
        }
        return rows.reversed()
    }

    // MARK: Settle up

    /// Every player's total across all the line-ups in the session, matched by player id.
    var totals: SessionTotals {
        if let session { return session.totals }
        var totals = SessionTotals()
        totals.add(players: zip(playerIDs, game.playerNames).map { Player(id: $0, name: $1) },
                   balances: game.balances, wins: Session.wins(in: game))
        return totals
    }

    var transfers: [Transfer] { totals.transfers }

    func winCount(for seat: Int) -> Int {
        game.events.filter { event in
            if case .win(let winner, _, _, _, _) = event { return winner == seat }
            return false
        }.count
    }

    /// Best balance first; first-seen order breaks ties.
    var standings: [Standing] {
        let totals = totals
        return totals.players.indices
            .map { Standing(id: $0, name: totals.players[$0].name, wins: totals.wins[$0],
                            balance: totals.balances[$0]) }
            .sorted { ($0.balance, -$0.id) > ($1.balance, -$1.id) }
    }

    /// Who took the night: one clear leader, a tie at the top, or nobody ahead.
    var nightResult: NightResult {
        let balances = totals.balances
        guard let top = balances.max(), top > 0 else { return .allSquare }
        let leaders = balances.indices.filter { balances[$0] == top }
        return leaders.count == 1 ? .winner(seat: leaders[0], amount: top) : .honoursEven(amount: top)
    }

    /// "Bev pays Joan"
    func transferNames(_ t: Transfer) -> String {
        let players = totals.players
        return "\(players[t.from].name) pays \(players[t.to].name)"
    }

    /// "Bev pays Joan $4.40"
    func transferText(_ t: Transfer) -> String {
        "\(transferNames(t)) \(Money.plain(t.amount))"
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
