import Foundation

// MARK: - Players

/// A person at the table. The id is stable: it is how balances from different line-ups
/// (and, later, different tables) are matched up. In the free version a player only
/// exists inside their session; in the paid version the id is the crew member's id.
nonisolated struct Player: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

// MARK: - Line-up

/// The 4 or 5 players at a table, that table's house rules and its hands.
nonisolated struct LineUp: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var players: [Player]
    var settings: GameSettings
    var events: [GameEvent]
    /// Who sat out and who they bet on, for the hands that were changed from the default.
    var handSetups: [HandSetupEntry]?
    /// `false` while Take your seats is still showing for this line-up.
    var started: Bool
    /// The last custom pie amount in dollars, and whether Other is the selected tile.
    var customLimitDollars: Int?
    var otherLimitSelected: Bool?

    init(id: UUID = UUID(), players: [Player], settings: GameSettings = GameSettings(),
         events: [GameEvent] = [], handSetups: [HandSetupEntry]? = nil, started: Bool = false,
         customLimitDollars: Int? = nil, otherLimitSelected: Bool? = nil) {
        self.id = id
        self.players = players
        self.settings = settings
        self.events = events
        self.handSetups = handSetups
        self.started = started
        self.customLimitDollars = customLimitDollars
        self.otherLimitSelected = otherLimitSelected
    }

    var game: Game {
        Game(playerNames: players.map(\.name), settings: settings, events: events,
             handSetups: handSetups ?? [])
    }

    /// Hands finished (a wrong challenge or a dead hand doesn't end the hand).
    var handsPlayed: Int { events.filter(\.endsHand).count }
}

// MARK: - Session

/// One or more line-ups playing in one stretch of up to 24 hours.
nonisolated struct Session: Codable, Equatable, Identifiable, Sendable {
    /// A session lasts at most this long from its first recorded hand.
    static let length: TimeInterval = 24 * 60 * 60

    var id: UUID
    var startedAt: Date
    var firstHandAt: Date?
    var endedAt: Date?
    var lineUps: [LineUp]
    /// Whether this session has already been counted against the free allowance.
    var countedAsFree: Bool?
    /// Other tables' results added by scanning (paid only).
    var addedTables: [TableResult]?
    /// When this session last changed. Decides which copy wins when two books meet.
    var modifiedAt: Date?

    init(id: UUID = UUID(), startedAt: Date, firstHandAt: Date? = nil, endedAt: Date? = nil,
         lineUps: [LineUp], countedAsFree: Bool? = nil, addedTables: [TableResult]? = nil) {
        self.id = id
        self.startedAt = startedAt
        self.firstHandAt = firstHandAt
        self.endedAt = endedAt
        self.lineUps = lineUps
        self.countedAsFree = countedAsFree
        self.addedTables = addedTables
    }

    var isRunning: Bool { endedAt == nil }

    /// The latest sign of change on this session.
    var lastChanged: Date { [modifiedAt, endedAt, firstHandAt].compactMap { $0 }.max() ?? startedAt }

    var handsPlayed: Int { lineUps.reduce(0) { $0 + $1.handsPlayed } }

    /// When recording stops. `nil` until the first hand is recorded.
    var expiresAt: Date? { firstHandAt.map { $0.addingTimeInterval(Self.length) } }

    func hasExpired(at date: Date) -> Bool { expiresAt.map { date >= $0 } ?? false }

    /// "Session ends at 7:40pm" shows for the last hour.
    func inLastHour(at date: Date) -> Bool {
        guard let expiresAt else { return false }
        return date < expiresAt && expiresAt.timeIntervalSince(date) <= 60 * 60
    }

    /// Every player's total across the line-ups (and added tables), matched by player id.
    var totals: SessionTotals {
        var totals = SessionTotals()
        for lineUp in lineUps {
            let game = lineUp.game
            totals.add(players: lineUp.players, balances: game.balances, wins: Self.wins(in: game))
        }
        for table in addedTables ?? [] {
            totals.add(players: table.players, balances: table.balances, wins: table.wins)
        }
        return totals
    }

    static func wins(in game: Game) -> [Int] {
        var wins = [Int](repeating: 0, count: game.playerNames.count)
        for event in game.events {
            if case .win(let winner, _, _, _, _) = event, wins.indices.contains(winner) { wins[winner] += 1 }
        }
        return wins
    }
}

// MARK: - Totals across line-ups

/// Each player's balance and wins, summed across line-ups by player id.
/// Players are listed in the order they first appear, so with one line-up an index is a seat.
nonisolated struct SessionTotals: Equatable, Sendable {
    private(set) var players: [Player] = []
    private(set) var balances: [Int] = []
    private(set) var wins: [Int] = []

    init() {}

    /// Adds one line-up's (or one table's) results. The latest name for an id wins.
    mutating func add(players newPlayers: [Player], balances newBalances: [Int], wins newWins: [Int]) {
        for (index, player) in newPlayers.enumerated() {
            let balance = newBalances.indices.contains(index) ? newBalances[index] : 0
            let won = newWins.indices.contains(index) ? newWins[index] : 0
            if let at = players.firstIndex(where: { $0.id == player.id }) {
                players[at].name = player.name
                balances[at] += balance
                wins[at] += won
            } else {
                players.append(player)
                balances.append(balance)
                wins.append(won)
            }
        }
    }

    /// Fewest payments that settle everyone, as indexes into `players`.
    var transfers: [Transfer] { Game.settleUp(balances: balances) }
}

// MARK: - Hands that were changed from the default

/// Who sat out a hand and who they bet on, when that differs from the default.
nonisolated struct HandSetupEntry: Codable, Equatable, Sendable {
    /// Zero-based hand number.
    var hand: Int
    /// Seat that sits out this hand, if it is not the default one.
    var sitter: Int?
    /// Seat the sitter-out bet on. `noBet` is an explicit "No bet"; `nil` is not decided yet.
    var bet: Int?

    static let noBet = -1
}

// MARK: - Another table's results

/// What a table's QR code carries once it has been read: that table's results.
nonisolated struct TableResult: Codable, Equatable, Identifiable, Sendable {
    /// The table id.
    var id: UUID
    var endedAt: Date
    var players: [Player]
    var balances: [Int]
    var wins: [Int]
    var handCount: Int
}

// MARK: - The save file

/// Everything saved: versioned JSON in Application Support.
nonisolated struct Library: Codable, Equatable, Sendable {
    static let currentVersion = 2

    var version: Int
    var sessions: [Session]
    var currentSessionID: UUID?
    /// Saved players (full version).
    var crew: [CrewMember]?
    /// Settle-up payments that have been ticked as paid (see `PaymentKey`).
    var paidPayments: [String]?
    /// The rules new sessions start with, and when they were last changed.
    var houseRules: GameSettings?
    var houseRulesChangedAt: Date?
    /// The name sent with the book.
    var ownerName: String?

    init(version: Int = Library.currentVersion, sessions: [Session] = [], currentSessionID: UUID? = nil,
         crew: [CrewMember]? = nil, paidPayments: [String]? = nil) {
        self.version = version
        self.sessions = sessions
        self.currentSessionID = currentSessionID
        self.crew = crew
        self.paidPayments = paidPayments
    }

    var currentSession: Session? {
        guard let id = currentSessionID else { return nil }
        return sessions.first { $0.id == id && $0.isRunning }
    }

    // MARK: Coding

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Reads a save file. A version 2 file loads as it is; the first version's file (one game,
    /// no ids) becomes one running session with one line-up. `modified` stamps that old game.
    static func decode(_ data: Data, modified: Date) -> Library? {
        if let library = try? makeDecoder().decode(Library.self, from: data) {
            return library.version <= currentVersion ? library : nil
        }
        guard let saved = try? JSONDecoder().decode(SavedGame.self, from: data) else { return nil }
        return migrate(saved, modified: modified)
    }

    /// The first version saved one game: four names, rules, a log and whether it was being played.
    /// A game being played becomes one running session with one line-up. One that was still on
    /// Take your seats becomes an ended session, kept only so its rules carry over.
    static func migrate(_ saved: SavedGame, modified: Date) -> Library {
        let valid = saved.playerNames.count == GameState.playerCount
        let running = valid && saved.inProgress
        let names = valid ? saved.playerNames : GameStore.emptyNames
        let lineUp = LineUp(players: names.map { Player(name: $0) },
                            settings: saved.settings, events: saved.events, started: running,
                            customLimitDollars: saved.customLimitDollars,
                            otherLimitSelected: saved.otherLimitSelected)
        let session = Session(startedAt: modified,
                              firstHandAt: saved.events.isEmpty ? nil : modified,
                              endedAt: running ? nil : modified,
                              lineUps: [lineUp])
        return Library(sessions: [session], currentSessionID: running ? session.id : nil)
    }
}
