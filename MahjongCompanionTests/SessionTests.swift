import Foundation
import Testing
@testable import MahjongCompanion

/// A clock the tests can move.
final class TestClock: @unchecked Sendable {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(hours: Double) { date = date.addingTimeInterval(hours * 3600) }
    func advance(minutes: Double) { date = date.addingTimeInterval(minutes * 60) }
}

func tempLibraryURL(named name: String = "library.json") -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
        .appendingPathComponent(name)
}

func writeFile(_ text: String, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
}

@MainActor
@Suite("Saved game migration")
struct MigrationTests {
    private let oldGame = #"{"playerNames":["Linda","Priya","Joan","Bev"],"settings":{"lossLimit":500,"jokerlessDoubles":true,"hotWall":false},"events":[{"wallGame":{}}],"inProgress":true}"#

    @Test func currentSavedGameLoadsAsOneSessionWithOneLineUp() throws {
        let url = tempLibraryURL(named: "game.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeFile(oldGame, to: url)

        let store = GameStore(fileURL: url)
        #expect(store.library.version == Library.currentVersion)
        #expect(store.library.sessions.count == 1)
        let session = try #require(store.session)
        #expect(session.lineUps.count == 1)
        #expect(session.isRunning)
        #expect(session.lineUps[0].players.map(\.name) == GameStore.sampleNames)
        #expect(Set(session.lineUps[0].players.map(\.id)).count == 4)      // every player has an id
        #expect(session.lineUps[0].events == [.wallGame])
        #expect(session.firstHandAt != nil)
        #expect(store.screen == .table)
        #expect(store.game.events == [.wallGame])
    }

    @Test func theMigratedGameIsSavedAsVersionTwoWithStableIds() throws {
        let url = tempLibraryURL(named: "game.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeFile(oldGame, to: url)

        let store = GameStore(fileURL: url)
        store.record(.wallGame)                                  // the first save
        let ids = store.playerIDs

        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\"version\":2"))
        let reloaded = GameStore(fileURL: url)
        #expect(reloaded.playerIDs == ids)                       // ids don't change on the next launch
        #expect(reloaded.game.events == [.wallGame, .wallGame])
        #expect(reloaded.library.sessions.count == 1)
    }

    @Test func aGameFromTheFirstVersionBesideTheNewFileIsPickedUp() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try writeFile(oldGame, to: folder.appendingPathComponent("game.json"))

        let store = GameStore(fileURL: folder.appendingPathComponent("library.json"))
        #expect(store.session?.lineUps.count == 1)
        #expect(store.names == GameStore.sampleNames)
        #expect(store.inProgress)
    }

    @Test func aGameStillOnTakeYourSeatsKeepsItsRulesButNoSession() throws {
        let url = tempLibraryURL(named: "game.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeFile(#"{"playerNames":["Linda","Priya","Joan","Bev"],"settings":{"lossLimit":700,"jokerlessDoubles":false,"hotWall":true},"events":[],"inProgress":false}"#,
                      to: url)
        let store = GameStore(fileURL: url)
        #expect(store.screen == .home)
        #expect(!store.hasRunningSession)
        #expect(store.settings.lossLimit == 700)
        #expect(!store.settings.jokerlessDoubles && store.settings.hotWall)
        #expect(store.names == GameStore.emptyNames)
    }

    @Test func aNewerFileIsNotLoaded() throws {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeFile(#"{"version":99,"sessions":[]}"#, to: url)
        #expect(GameStore(fileURL: url).library.sessions.isEmpty)
    }

    @Test func settingsFromBeforeSitterOutBetsDefaultToYes() throws {
        let decoded = try JSONDecoder().decode(GameSettings.self,
                                               from: Data(#"{"lossLimit":300,"jokerlessDoubles":true,"hotWall":false}"#.utf8))
        #expect(decoded.sitterOutBets)
        #expect(decoded.lossLimit == 300)
    }
}

@MainActor
@Suite("Sessions and line-ups")
struct SessionFlowTests {
    private func store(_ clock: TestClock = TestClock()) -> (GameStore, URL, TestClock) {
        let url = tempLibraryURL()
        return (GameStore(fileURL: url, now: { clock.date }), url, clock)
    }

    private func deal(_ store: GameStore, _ names: [String] = GameStore.sampleNames,
                      settings: GameSettings = GameSettings()) {
        store.startPlaying(names: names, settings: settings)
    }

    @Test func freshInstallOpensOnHome() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(store.screen == .home)
        #expect(!store.hasRunningSession)
    }

    @Test func startingASessionOpensTakeYourSeats() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        store.startSession()
        #expect(store.screen == .setup)
        #expect(store.names == GameStore.emptyNames)
        deal(store)
        #expect(store.screen == .table)
        #expect(store.library.sessions.count == 1)
    }

    @Test func aRunningSessionOpensOnItsTableNextLaunch() {
        let (store, url, clock) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        store.record(.wallGame)
        let relaunched = GameStore(fileURL: url, now: { clock.date })
        #expect(relaunched.screen == .table)
        #expect(relaunched.game.events == [.wallGame])
    }

    @Test func changePlayersStartsANewLineUpWithTheNamesFilledIn() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        store.record(.wallGame)
        store.changePlayers()
        #expect(store.screen == .setup)
        #expect(store.names == GameStore.sampleNames)
        #expect(store.session?.lineUps.count == 2)
        #expect(store.session?.lineUps[0].events == [.wallGame])      // the first line-up stays as it was
        #expect(store.game.events.isEmpty)
    }

    @Test func changePlayersCanBeCancelled() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        store.record(.wallGame)
        store.changePlayers()
        #expect(store.canReturnToPreviousLineUp)
        store.returnToPreviousLineUp()
        #expect(store.screen == .table)
        #expect(store.session?.lineUps.count == 1)
        #expect(store.game.events == [.wallGame])
    }

    @Test func aPlayerWhoStaysKeepsTheirId() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        let before = store.playerIDs
        store.changePlayers()
        let players = store.makePlayers(names: ["Linda", "Priya", "Joan", "Dana"])
        #expect(players.prefix(3).map(\.id) == Array(before.prefix(3)))
        #expect(players[3].id != before[3])
    }

    @Test func settleUpCombinesLineUpsByPlayerId() throws {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store, ["Linda", "Priya", "Joan", "Bev"])
        store.record(.win(winner: 0, source: .discard(from: 3), value: 25, jokers: .withJokers))
        let first = store.state.balances

        store.changePlayers()
        store.startPlaying(names: ["Linda", "Priya", "Joan", "Dana"], settings: GameSettings(),
                           players: store.makePlayers(names: ["Linda", "Priya", "Joan", "Dana"]))
        store.record(.win(winner: 0, source: .selfPick, value: 25, jokers: .withJokers))
        let second = store.state.balances

        let totals = store.totals
        let byName = Dictionary(uniqueKeysWithValues: zip(totals.players.map(\.name), totals.balances))
        #expect(byName["Linda"] == first[0] + second[0])
        #expect(byName["Priya"] == first[1] + second[1])
        #expect(byName["Bev"] == first[3])                      // only in the first line-up
        #expect(byName["Dana"] == second[3])                    // only in the second
        #expect(totals.balances.reduce(0, +) == 0)
        #expect(totals.players.count == 5)
        // Linda has two wins, one per line-up.
        let lindaIndex = try #require(totals.players.firstIndex { $0.name == "Linda" })
        #expect(totals.wins[lindaIndex] == 2)
        // Payments come from the combined totals, fewest first.
        let paid = store.transfers.reduce(0) { $0 + $1.amount }
        #expect(paid == totals.balances.filter { $0 > 0 }.reduce(0, +))
    }

    @Test func theLossLimitAppliesPerLineUpNotPerSession() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let rules = GameSettings(lossLimit: 500)
        deal(store, settings: rules)
        // Bev calls mahjong by mistake: 2 x $5.00 owed, but only $5.00 of pie.
        store.record(.falseMahjong(by: 3, survivor: 0, value: 500))
        #expect(store.balance(3) == -500)

        store.changePlayers()
        store.startPlaying(names: GameStore.sampleNames, settings: rules,
                           players: store.makePlayers(names: GameStore.sampleNames))
        #expect(store.balance(3) == 0)                          // a new line-up, a fresh pie
        store.record(.falseMahjong(by: 3, survivor: 0, value: 500))
        #expect(store.balance(3) == -500)

        let bev = store.totals.players.firstIndex { $0.name == "Bev" }!
        #expect(store.totals.balances[bev] == -1000)            // $10 down across the session
    }

    @Test func endingASessionGoesHomeAndKeepsIt() {
        let (store, url, clock) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        store.record(.wallGame)
        clock.advance(hours: 1)
        store.endSession()
        #expect(store.screen == .home)
        #expect(store.library.sessions.count == 1)
        #expect(store.library.sessions[0].endedAt == clock.date)
        #expect(store.library.currentSession == nil)
        // And it stays ended after a relaunch.
        #expect(GameStore(fileURL: url, now: { clock.date }).screen == .home)
    }

    @Test func aSessionWithNoHandsIsNotKept() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        store.endSession()
        #expect(store.library.sessions.isEmpty)
        store.startSession()
        store.cancelEmptySession()
        #expect(store.library.sessions.isEmpty)
        #expect(store.screen == .home)
    }

    @Test func aNewSessionCarriesOverTheLastRules() {
        let (store, url, _) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store, settings: GameSettings(lossLimit: 1000, jokerlessDoubles: false, hotWall: true))
        store.record(.wallGame)
        store.endSession()
        store.startSession()
        #expect(store.settings.lossLimit == 1000)
        #expect(!store.settings.jokerlessDoubles && store.settings.hotWall)
        #expect(store.names == GameStore.emptyNames)           // but nobody is seated
    }

    @Test func aSessionLastsTwentyFourHoursFromItsFirstHand() {
        let (store, url, clock) = store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        deal(store)
        #expect(store.sessionEndsAt == nil)                    // the clock starts at the first hand
        clock.advance(hours: 5)
        store.record(.wallGame)
        let first = clock.date
        #expect(store.sessionEndsAt == first.addingTimeInterval(24 * 3600))

        clock.advance(hours: 22.5)
        #expect(!store.sessionIsOver())
        #expect(store.session?.inLastHour(at: clock.date) == false)
        clock.advance(hours: 1)
        #expect(store.session?.inLastHour(at: clock.date) == true)
        store.record(.wallGame)
        #expect(store.game.events.count == 2)

        clock.advance(hours: 1)                                // 24.5 hours in
        #expect(store.sessionIsOver())
        store.record(.wallGame)                                // no more hands
        #expect(store.game.events.count == 2)
    }
}
