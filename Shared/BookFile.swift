import Foundation

/// The "Pass on the scores" file: UTF-8 JSON, `.mahjtally`, `application/json`.
///
/// Platform-neutral on purpose, so other apps (Android) can read and write it. It is its own set of
/// types with explicit camelCase keys, so it never depends on Swift property names or on how the
/// app saves its own data. The full schema is in docs/pass-on-the-scores-format.md.
///
/// - dates: ISO 8601 in UTC, whole seconds ("2026-12-19T12:15:00Z")
/// - money: integer cents
/// - ids: UUID strings
/// - enums: lowercase strings
nonisolated enum BookFile {
    /// The format this app writes and the newest it can read.
    static let formatVersion = 1

    // MARK: Writing

    static func encode(_ book: Book) throws -> Data {
        try encoder.encode(Root(book))
    }

    // MARK: Reading

    /// Reads the current format. Throws `newerFormat` for a higher `formatVersion` (before looking
    /// at anything else in the file) and `notABook` if it isn't one of ours. Unknown fields are ignored.
    static func decode(_ data: Data) throws -> Book {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { throw BookError.notABook }
        guard envelope.formatVersion <= formatVersion else { throw BookError.newerFormat }
        guard envelope.formatVersion >= 1,
              let root = try? decoder.decode(Root.self, from: data),
              let book = try? root.book() else { throw BookError.notABook }
        return book
    }

    // MARK: Dates

    private static func formatter(fractional: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return formatter
    }

    static func string(from date: Date) -> String { formatter(fractional: false).string(from: date) }

    static func date(from string: String) -> Date? {
        formatter(fractional: false).date(from: string) ?? formatter(fractional: true).date(from: string)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(BookFile.string(from: date))
        }
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = BookFile.date(from: text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                        debugDescription: "Not an ISO 8601 date: \(text)"))
            }
            return date
        }
        return decoder
    }

    // MARK: The file

    private struct Envelope: Decodable {
        var formatVersion: Int
    }

    private struct Root: Codable {
        var formatVersion: Int
        var sentAt: Date
        var sender: String?
        var sessions: [SessionFile]
        var crew: [CrewFile]
        var paidPayments: [String]
        var houseRules: RulesFile?
        var houseRulesChangedAt: Date?

        enum CodingKeys: String, CodingKey {
            case formatVersion, sentAt, sender, sessions, crew, paidPayments, houseRules, houseRulesChangedAt
        }

        init(_ book: Book) {
            formatVersion = BookFile.formatVersion
            sentAt = book.sentAt
            sender = book.sender
            sessions = book.sessions.map(SessionFile.init)
            crew = book.crew.map(CrewFile.init)
            paidPayments = book.paidPayments
            houseRules = book.houseRules.map(RulesFile.init)
            houseRulesChangedAt = book.houseRulesChangedAt
        }

        func book() throws -> Book {
            Book(format: Book.currentFormat, sentAt: sentAt, sender: sender,
                 sessions: try sessions.map { try $0.session() }, crew: crew.map { $0.member() },
                 paidPayments: paidPayments, houseRules: houseRules?.settings,
                 houseRulesChangedAt: houseRulesChangedAt)
        }
    }

    private struct PlayerFile: Codable {
        var id: UUID
        var name: String

        enum CodingKeys: String, CodingKey { case id, name }

        init(_ player: Player) { id = player.id; name = player.name }
        var player: Player { Player(id: id, name: name) }
    }

    private struct CrewFile: Codable {
        var id: UUID
        var name: String
        var archived: Bool
        var addedAt: Date
        var modifiedAt: Date?

        enum CodingKeys: String, CodingKey { case id, name, archived, addedAt, modifiedAt }

        init(_ member: CrewMember) {
            id = member.id; name = member.name; archived = member.archived
            addedAt = member.addedAt; modifiedAt = member.modifiedAt
        }

        func member() -> CrewMember {
            var member = CrewMember(id: id, name: name, archived: archived, addedAt: addedAt)
            member.modifiedAt = modifiedAt
            return member
        }
    }

    /// The house rules. `lossLimitCents` is always written; `null` means no limit.
    private struct RulesFile: Codable {
        var lossLimitCents: Int?
        var jokerlessDoubles: Bool
        var hotWall: Bool
        var sitterOutBets: Bool

        enum CodingKeys: String, CodingKey { case lossLimitCents, jokerlessDoubles, hotWall, sitterOutBets }

        init(_ settings: GameSettings) {
            lossLimitCents = settings.lossLimit
            jokerlessDoubles = settings.jokerlessDoubles
            hotWall = settings.hotWall
            sitterOutBets = settings.sitterOutBets
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // Absent means the usual $5 limit; present and null means no limit.
            lossLimitCents = c.contains(.lossLimitCents) ? try c.decodeIfPresent(Int.self, forKey: .lossLimitCents) : 500
            jokerlessDoubles = try c.decodeIfPresent(Bool.self, forKey: .jokerlessDoubles) ?? true
            hotWall = try c.decodeIfPresent(Bool.self, forKey: .hotWall) ?? false
            sitterOutBets = try c.decodeIfPresent(Bool.self, forKey: .sitterOutBets) ?? true
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(lossLimitCents, forKey: .lossLimitCents)
            try c.encode(jokerlessDoubles, forKey: .jokerlessDoubles)
            try c.encode(hotWall, forKey: .hotWall)
            try c.encode(sitterOutBets, forKey: .sitterOutBets)
        }

        var settings: GameSettings {
            GameSettings(lossLimit: lossLimitCents, jokerlessDoubles: jokerlessDoubles,
                         hotWall: hotWall, sitterOutBets: sitterOutBets)
        }
    }

    private struct HandSetupFile: Codable {
        var hand: Int
        var sitter: Int?
        /// The seat the sitter-out bet on.
        var bet: Int?
        /// Present and true when the sitter-out explicitly chose "No bet".
        var noBet: Bool?

        enum CodingKeys: String, CodingKey { case hand, sitter, bet, noBet }

        init(_ entry: HandSetupEntry) {
            hand = entry.hand
            sitter = entry.sitter
            if entry.bet == HandSetupEntry.noBet { noBet = true } else { bet = entry.bet }
        }

        var entry: HandSetupEntry {
            HandSetupEntry(hand: hand, sitter: sitter, bet: noBet == true ? HandSetupEntry.noBet : bet)
        }
    }

    private struct LineUpFile: Codable {
        var id: UUID
        var players: [PlayerFile]
        var rules: RulesFile
        var events: [EventFile]
        var handSetups: [HandSetupFile]?
        var started: Bool
        var customLimitCents: Int?
        var otherLimitSelected: Bool?

        enum CodingKeys: String, CodingKey {
            case id, players, rules, events, handSetups, started, customLimitCents, otherLimitSelected
        }

        init(_ lineUp: LineUp) {
            id = lineUp.id
            players = lineUp.players.map(PlayerFile.init)
            rules = RulesFile(lineUp.settings)
            events = lineUp.events.map(EventFile.init)
            handSetups = lineUp.handSetups?.map(HandSetupFile.init)
            started = lineUp.started
            customLimitCents = lineUp.customLimitDollars.map { $0 * 100 }
            otherLimitSelected = lineUp.otherLimitSelected
        }

        func lineUp() throws -> LineUp {
            LineUp(id: id, players: players.map(\.player), settings: rules.settings,
                   events: try events.map { try $0.event() }, handSetups: handSetups?.map(\.entry),
                   started: started, customLimitDollars: customLimitCents.map { $0 / 100 },
                   otherLimitSelected: otherLimitSelected)
        }
    }

    private struct TableResultFile: Codable {
        var id: UUID
        var endedAt: Date
        var players: [PlayerFile]
        var balancesCents: [Int]
        var wins: [Int]
        var handCount: Int

        enum CodingKeys: String, CodingKey { case id, endedAt, players, balancesCents, wins, handCount }

        init(_ table: TableResult) {
            id = table.id; endedAt = table.endedAt; players = table.players.map(PlayerFile.init)
            balancesCents = table.balances; wins = table.wins; handCount = table.handCount
        }

        var result: TableResult {
            TableResult(id: id, endedAt: endedAt, players: players.map(\.player),
                        balances: balancesCents, wins: wins, handCount: handCount)
        }
    }

    private struct SessionFile: Codable {
        var id: UUID
        var startedAt: Date
        var firstHandAt: Date?
        var endedAt: Date?
        var modifiedAt: Date?
        var countedAsFree: Bool?
        var lineUps: [LineUpFile]
        var addedTables: [TableResultFile]?

        enum CodingKeys: String, CodingKey {
            case id, startedAt, firstHandAt, endedAt, modifiedAt, countedAsFree, lineUps, addedTables
        }

        init(_ session: Session) {
            id = session.id; startedAt = session.startedAt; firstHandAt = session.firstHandAt
            endedAt = session.endedAt; modifiedAt = session.modifiedAt; countedAsFree = session.countedAsFree
            lineUps = session.lineUps.map(LineUpFile.init)
            addedTables = session.addedTables?.map(TableResultFile.init)
        }

        func session() throws -> Session {
            var session = Session(id: id, startedAt: startedAt, firstHandAt: firstHandAt, endedAt: endedAt,
                                  lineUps: try lineUps.map { try $0.lineUp() }, countedAsFree: countedAsFree,
                                  addedTables: addedTables?.map(\.result))
            session.modifiedAt = modifiedAt
            return session
        }
    }

    /// One hand's event. `type` says which, and only the fields that event uses are written.
    private struct EventFile: Codable {
        var type: String
        var winner: Int?
        /// "discard" or "selfpick".
        var source: String?
        /// The thrower's seat, for a win on a discard.
        var from: Int?
        var valueCents: Int?
        /// "withjokers", "jokerless" or "singlesandpairs".
        var jokers: String?
        var thrownInHotWall: Bool?
        var caller: Int?
        var by: Int?
        var survivor: Int?
        var to: Int?
        var player: Int?

        enum CodingKeys: String, CodingKey {
            case type, winner, source, from, valueCents, jokers, thrownInHotWall
            case caller, by, survivor, to, player
        }

        init(_ event: GameEvent) {
            switch event {
            case let .win(winner, source, value, jokers, hot):
                type = "win"; self.winner = winner; valueCents = value; thrownInHotWall = hot
                switch source {
                case .discard(let from): self.source = "discard"; self.from = from
                case .selfPick: self.source = "selfpick"
                }
                switch jokers {
                case .withJokers: self.jokers = "withjokers"
                case .jokerless: self.jokers = "jokerless"
                case .singlesAndPairs: self.jokers = "singlesandpairs"
                }
            case .wallGame:
                type = "wallgame"
            case .abandoned(let caller):
                type = "abandoned"; self.caller = caller
            case let .wrongTileNamed(by, winner, value):
                type = "wrongtilenamed"; self.by = by; self.winner = winner; valueCents = value
            case let .falseMahjong(by, survivor, value):
                type = "falsemahjong"; self.by = by; self.survivor = survivor; valueCents = value
            case let .wrongChallenge(by, to):
                type = "wrongchallenge"; self.by = by; self.to = to
            case .markedDead(let player):
                type = "markeddead"; self.player = player
            }
        }

        func event() throws -> GameEvent {
            func need<T>(_ value: T?) throws -> T {
                guard let value else { throw BookError.notABook }
                return value
            }
            switch type.lowercased() {
            case "win":
                let source: WinSource
                switch try need(self.source).lowercased() {
                case "discard": source = .discard(from: try need(from))
                case "selfpick": source = .selfPick
                default: throw BookError.notABook
                }
                let jokers: JokerType
                switch try need(self.jokers).lowercased() {
                case "withjokers": jokers = .withJokers
                case "jokerless": jokers = .jokerless
                case "singlesandpairs": jokers = .singlesAndPairs
                default: throw BookError.notABook
                }
                return .win(winner: try need(winner), source: source, value: try need(valueCents),
                            jokers: jokers, thrownInHotWall: thrownInHotWall ?? false)
            case "wallgame": return .wallGame
            case "abandoned": return .abandoned(caller: try need(caller))
            case "wrongtilenamed":
                return .wrongTileNamed(by: try need(by), winner: try need(winner), value: try need(valueCents))
            case "falsemahjong":
                return .falseMahjong(by: try need(by), survivor: try need(survivor), value: try need(valueCents))
            case "wrongchallenge": return .wrongChallenge(by: try need(by), to: try need(to))
            case "markeddead": return .markedDead(player: try need(player))
            default: throw BookError.notABook
            }
        }
    }
}
