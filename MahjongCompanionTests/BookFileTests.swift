import Foundation
import Testing
@testable import MahjongCompanion

/// The platform-neutral "Pass on the scores" file (docs/pass-on-the-scores-format.md).
@MainActor
@Suite("Pass on the scores file format")
struct BookFileTests {
    private let newerMessage = "This was sent from a newer version of MahjTally. Update the app to add these scores."

    /// The complete example in the doc.
    private func exampleData() throws -> Data {
        let doc = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/pass-on-the-scores-format.md")
        let text = try String(contentsOf: doc, encoding: .utf8)
        let start = try #require(text.range(of: "## Complete example\n\n```json\n"))
        let rest = text[start.upperBound...]
        let end = try #require(rest.range(of: "\n```"))
        return Data(rest[..<end.lowerBound].utf8)
    }

    private func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// A book with every kind of event, a bet, a limit, a table and ticked payments.
    private func richBook() -> Book {
        let players = ["Linda", "Priya", "Joan", "Bev", "Ruth"].map { Player(name: $0) }
        let events: [GameEvent] = [
            .win(winner: 2, source: .selfPick, value: 25, jokers: .withJokers),
            .win(winner: 0, source: .discard(from: 3), value: 30, jokers: .jokerless, thrownInHotWall: true),
            .win(winner: 1, source: .discard(from: 0), value: 50, jokers: .singlesAndPairs),
            .wrongChallenge(by: 1, to: 2), .markedDead(player: 3), .wallGame,
            .wrongTileNamed(by: 3, winner: 2, value: 25), .falseMahjong(by: 0, survivor: 1, value: 35),
            .abandoned(caller: 2),
        ]
        let lineUp = LineUp(players: players, settings: GameSettings(lossLimit: nil, jokerlessDoubles: false, hotWall: true, sitterOutBets: false),
                            events: events,
                            handSetups: [HandSetupEntry(hand: 1, sitter: 2, bet: 0), HandSetupEntry(hand: 2, sitter: nil, bet: HandSetupEntry.noBet)],
                            started: true, customLimitDollars: 12, otherLimitSelected: true)
        var session = Session(startedAt: Date(timeIntervalSince1970: 1_800_000_000),
                              firstHandAt: Date(timeIntervalSince1970: 1_800_000_600),
                              endedAt: Date(timeIntervalSince1970: 1_800_010_000),
                              lineUps: [lineUp], countedAsFree: true,
                              addedTables: [TableResult(id: UUID(), endedAt: Date(timeIntervalSince1970: 1_800_009_000),
                                                        players: [Player(name: "Meg")], balances: [-100], wins: [0], handCount: 4)])
        session.modifiedAt = Date(timeIntervalSince1970: 1_800_010_100)
        var member = CrewMember(name: "Linda", archived: true, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
        member.modifiedAt = Date(timeIntervalSince1970: 1_700_000_500)
        return Book(format: Book.currentFormat, sentAt: Date(timeIntervalSince1970: 1_800_020_000), sender: "Priya",
                    sessions: [session], crew: [member, CrewMember(name: "Priya", addedAt: Date(timeIntervalSince1970: 1_700_000_000))],
                    paidPayments: ["a|b|c|150"], houseRules: GameSettings(lossLimit: 1000), houseRulesChangedAt: Date(timeIntervalSince1970: 1_700_000_900))
    }

    @Test func aBookRoundTripsThroughTheFile() throws {
        let book = richBook()
        let data = try book.fileData()
        #expect(try Book.read(data) == book)
    }

    @Test func aThreePlayerSessionRoundTripsThroughTheFile() throws {
        let players = ["Linda", "Priya", "Joan"].map { Player(name: $0) }
        let events: [GameEvent] = [.win(winner: 1, source: .discard(from: 2), value: 25, jokers: .withJokers), .wallGame]
        let lineUp = LineUp(players: players, settings: GameSettings(), events: events, started: true)
        let session = Session(startedAt: Date(timeIntervalSince1970: 1_800_000_000),
                              firstHandAt: Date(timeIntervalSince1970: 1_800_000_600),
                              endedAt: Date(timeIntervalSince1970: 1_800_010_000), lineUps: [lineUp])
        let book = Book(format: Book.currentFormat, sentAt: Date(timeIntervalSince1970: 1_800_020_000), sender: "Linda",
                        sessions: [session], crew: [], paidPayments: [], houseRules: nil, houseRulesChangedAt: nil)
        let read = try Book.read(try book.fileData())
        #expect(read == book)
        #expect(read.sessions[0].lineUps[0].game.seats == 3)
        #expect(read.sessions[0].totals.balances == [-25, 75, -50])
    }

    @Test func theFileIsPlainJsonWithTheAgreedShape() throws {
        let data = try richBook().fileData()
        let root = try json(data)
        #expect(root["formatVersion"] as? Int == 1)
        #expect(root["sentAt"] as? String == "2027-01-15T13:33:20Z")             // ISO 8601, UTC
        let session = try #require((root["sessions"] as? [[String: Any]])?.first)
        let lineUp = try #require((session["lineUps"] as? [[String: Any]])?.first)
        let rules = try #require(lineUp["rules"] as? [String: Any])
        #expect(rules["lossLimitCents"] is NSNull)                                  // no limit is explicit
        #expect(lineUp["customLimitCents"] as? Int == 1200)                         // cents, not dollars
        let events = try #require(lineUp["events"] as? [[String: Any]])
        #expect(events[0]["type"] as? String == "win" && events[0]["source"] as? String == "selfpick")
        #expect(events[0]["jokers"] as? String == "withjokers" && events[0]["valueCents"] as? Int == 25)
        #expect(events[1]["source"] as? String == "discard" && events[1]["from"] as? Int == 3)
        #expect(events.map { $0["type"] as? String } ==
                ["win", "win", "win", "wrongchallenge", "markeddead", "wallgame", "wrongtilenamed", "falsemahjong", "abandoned"])
        let setups = try #require(lineUp["handSetups"] as? [[String: Any]])
        #expect(setups[0]["bet"] as? Int == 0 && setups[1]["noBet"] as? Bool == true)
        // Nothing but strings, integers, booleans, null, arrays and objects: no floats for money, no raw dates.
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(!text.contains("timeIntervalSince") && !text.contains("e+0"))
    }

    @Test func theExampleInTheDocImports() throws {
        let book = try Book.read(try exampleData())
        #expect(book.sender == "Priya")
        #expect(book.sentAt == Date(timeIntervalSince1970: 1_797_682_500))
        #expect(book.crew.map(\.name) == ["Linda", "Priya", "Joan", "Bev"])
        #expect(book.crew[3].archived && book.crew[1].modifiedAt != nil)
        #expect(book.paidPayments.count == 1)
        #expect(book.houseRules == GameSettings(lossLimit: 500))
        let session = try #require(book.sessions.first)
        #expect(session.addedTables?.count == 1 && session.addedTables?[0].balances == [100, -100])
        let lineUp = try #require(session.lineUps.first)
        #expect(lineUp.players.map(\.name) == ["Linda", "Priya", "Joan", "Bev"])
        #expect(lineUp.events.count == 9)
        #expect(lineUp.events[1] == .win(winner: 0, source: .discard(from: 3), value: 30, jokers: .jokerless))
        #expect(lineUp.events[5] == .win(winner: 1, source: .discard(from: 0), value: 50, jokers: .singlesAndPairs))
        #expect(lineUp.events[8] == .abandoned(caller: 2))
        #expect(session.handsPlayed == 7)
        // And it is a book the app can merge in.
        let merged = Library().merged(with: book)
        #expect(merged.summary.newSessions == 1 && merged.summary.newPlayers.count == 4)
    }

    @Test func aNewerFormatVersionIsRejected() throws {
        // Even when the rest of the file is in a shape this version couldn't read.
        let future = Data(#"{"formatVersion": 2, "somethingNew": [1, 2, 3]}"#.utf8)
        #expect(throws: BookError.newerFormat) { try Book.read(future) }
        var root = try json(try exampleData())
        root["formatVersion"] = 99
        let newer = try JSONSerialization.data(withJSONObject: root)
        #expect(throws: BookError.newerFormat) { try Book.read(newer) }
        let inbox = BookInbox()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("newer-\(UUID().uuidString).mahjtally")
        try newer.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        inbox.open(url, access: Access.sample(full: true))
        #expect(inbox.pending == nil && inbox.problem == newerMessage)
    }

    @Test func unknownFieldsAreIgnored() throws {
        var root = try json(try exampleData())
        root["somethingNew"] = ["a": 1]
        var sessions = try #require(root["sessions"] as? [[String: Any]])
        sessions[0]["colour"] = "green"
        var lineUps = try #require(sessions[0]["lineUps"] as? [[String: Any]])
        var events = try #require(lineUps[0]["events"] as? [[String: Any]])
        events[0]["emoji"] = "tile"
        lineUps[0]["events"] = events
        lineUps[0]["rules"] = ["lossLimitCents": 500, "jokerlessDoubles": true, "hotWall": false,
                               "sitterOutBets": true, "newRule": true]
        sessions[0]["lineUps"] = lineUps
        root["sessions"] = sessions
        let data = try JSONSerialization.data(withJSONObject: root)
        let withExtras = try Book.read(data)
        let plain = try Book.read(try exampleData())
        #expect(withExtras == plain)
    }

    @Test func aMissingLossLimitMeansTheUsualOneAndNullMeansNone() throws {
        func limit(_ rules: String) throws -> Int? {
            var root = try json(try exampleData())
            var sessions = try #require(root["sessions"] as? [[String: Any]])
            var lineUps = try #require(sessions[0]["lineUps"] as? [[String: Any]])
            lineUps[0]["rules"] = try JSONSerialization.jsonObject(with: Data(rules.utf8))
            sessions[0]["lineUps"] = lineUps
            root["sessions"] = sessions
            return try Book.read(try JSONSerialization.data(withJSONObject: root)).sessions[0].lineUps[0].settings.lossLimit
        }
        #expect(try limit("{}") == 500)
        #expect(try limit(#"{"lossLimitCents": null}"#) == nil)
        #expect(try limit(#"{"lossLimitCents": 300}"#) == 300)
    }

    @Test func datesAcceptFractionalSecondsAndEnumsAnyCase() throws {
        var root = try json(try exampleData())
        root["sentAt"] = "2026-12-19T12:15:00.250Z"
        let data = try JSONSerialization.data(withJSONObject: root)
        #expect(try Book.read(data).sentAt.timeIntervalSince1970.rounded(.down) == 1_797_682_500)
        let text = try #require(String(data: try exampleData(), encoding: .utf8))
            .replacingOccurrences(of: #""selfpick""#, with: #""SelfPick""#)
        #expect(try Book.read(Data(text.utf8)).sessions[0].lineUps[0].events[0]
                == .win(winner: 2, source: .selfPick, value: 25, jokers: .withJokers))
    }

    @Test func garbageIsNotABook() throws {
        #expect(throws: BookError.notABook) { try Book.read(Data("{}".utf8)) }
        #expect(throws: BookError.notABook) { try Book.read(Data(#"{"formatVersion": 1}"#.utf8)) }
        #expect(throws: BookError.notABook) { try Book.read(Data("[1,2]".utf8)) }
        let text = try #require(String(data: try exampleData(), encoding: .utf8))
            .replacingOccurrences(of: #""type": "wallgame""#, with: #""type": "dance""#)
        #expect(throws: BookError.notABook) { try Book.read(Data(text.utf8)) }
    }

    @Test func theFirstTestFlightFormatStillOpens() throws {
        let book = richBook()
        // What the first builds wrote: the app's own JSON layout, zlib-compressed.
        let old = try (Library.makeEncoder().encode(book) as NSData).compressed(using: .zlib) as Data
        #expect(try Book.read(old) == book)
        var future = book
        future.format = 2
        let newer = try (Library.makeEncoder().encode(future) as NSData).compressed(using: .zlib) as Data
        #expect(throws: BookError.newerFormat) { try Book.read(newer) }
        #expect(Book.isBookFile(URL(fileURLWithPath: "/x/Mahjong scores.mahjongbook")))
        #expect(Book.isBookFile(URL(fileURLWithPath: "/x/Mahjong scores.MAHJTALLY")))
        #expect(!Book.isBookFile(URL(fileURLWithPath: "/x/scores.json")))
    }
}
