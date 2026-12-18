import Foundation
import Testing
@testable import MahjongCompanion

@MainActor
@Suite("Multiple tables")
struct TableShareTests {
    private func names(_ list: [String]) -> [Player] { list.map { Player(name: $0) } }

    private func payload(table: UUID = UUID(), session: UUID = UUID(), players: [Player],
                         balances: [Int], hands: Int = 9, full: Bool? = true) -> TablePayload {
        var p = TablePayload(
            v: TablePayload.currentVersion, s: session, t: table, e: 1_800_000_000,
            p: players.indices.map { .init(i: players[$0].id, n: players[$0].name, b: balances[$0], w: $0 == 0 ? 1 : 0) },
            h: hands, f: full, c: "")
        p.c = TableShare.checksum(of: p)
        return p
    }

    private func store(_ list: [String]) -> (GameStore, [Player], URL) {
        let url = tempLibraryURL()
        let store = GameStore(fileURL: url, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        let players = names(list)
        store.startSession()
        store.startPlaying(names: list, settings: GameSettings(), players: players)
        store.record(.win(winner: 0, source: .selfPick, value: 25, jokers: .withJokers))
        return (store, players, url)
    }

    @Test func payloadRoundTrips() throws {
        let players = names(["Ruth", "Carol", "Miriam", "Sandy"])
        let original = payload(players: players, balances: [450, -150, -150, -150])
        let text = try #require(TableShare.encode(original))
        #expect(try TableShare.decode(text) == original)
        #expect(text.count < 600)                                    // small enough for a QR code
    }

    @Test func aTableMakesItsOwnPayload() throws {
        let (store, players, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let made = try #require(store.ownTablePayload())
        #expect(made.p.map(\.n) == ["Linda", "Priya", "Joan", "Bev"])
        #expect(made.p.map(\.i) == players.map(\.id))
        #expect(made.p.map(\.b).reduce(0, +) == 0)
        #expect(made.h == 1 && made.f == true)
        #expect(try TableShare.decode(try #require(TableShare.encode(made))) == made)
        #expect(store.ownTablePayload() == made)                     // showing it again gives the same code
    }

    @Test func aChangedCodeFailsItsChecksum() throws {
        var bad = payload(players: names(["A", "B", "C", "D"]), balances: [300, -100, -100, -100])
        bad.p[0].b = 900                                             // someone tampers with the winnings
        let text = try #require(TableShare.encode(bad))
        #expect(throws: TableShareError.checksumFailed) { try TableShare.decode(text) }
    }

    @Test func nonsenseIsNotACode() {
        #expect(throws: TableShareError.notACode) { try TableShare.decode("hello") }
        #expect(throws: TableShareError.notACode) { try TableShare.decode("aGVsbG8=") }
    }

    @Test func aCodeWithoutThePaidFlagIsRejected() throws {
        let missing = payload(players: names(["A", "B", "C", "D"]), balances: [0, 0, 0, 0], full: nil)
        #expect(throws: TableShareError.notFullVersion) { try TableShare.decode(try #require(TableShare.encode(missing))) }
        let off = payload(players: names(["A", "B", "C", "D"]), balances: [0, 0, 0, 0], full: false)
        #expect(throws: TableShareError.notFullVersion) { try TableShare.decode(try #require(TableShare.encode(off))) }
    }

    @Test func aNewerFormatIsRejected() throws {
        var future = payload(players: names(["A", "B", "C", "D"]), balances: [0, 0, 0, 0])
        future.v = 2
        future.c = TableShare.checksum(of: future)
        #expect(throws: TableShareError.unsupportedVersion) { try TableShare.decode(try #require(TableShare.encode(future))) }
    }

    @Test func scanningTheSameTableTwiceDoesNothing() {
        let (store, _, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let code = payload(players: names(["Ruth", "Carol", "Miriam", "Sandy"]), balances: [450, -150, -150, -150])
        #expect(store.addTable(code) == .added)
        #expect(store.addTable(code) == .alreadyAdded)
        #expect(store.addedTables.count == 1)
        #expect(store.session!.hasTable(code.t))
    }

    @Test func aPhoneCannotScanItsOwnTable() throws {
        let (store, _, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(store.addTable(try #require(store.ownTablePayload())) == .alreadyAdded)
    }

    @Test func atMostFourTables() {
        let (store, _, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        for _ in 0..<3 { #expect(store.addTable(payload(players: names(["A", "B", "C", "D"]), balances: [0, 0, 0, 0])) == .added) }
        #expect(store.session!.canAddTable == false)
        #expect(store.addTable(payload(players: names(["E", "F", "G", "H"]), balances: [0, 0, 0, 0])) == .tooManyTables)
        #expect(store.session!.tableCount == 4)
        #expect(TableShare.maxTables == 4)
    }

    @Test func playersMatchByIDThenByName() {
        let local = names(["Linda", "Priya", "Joan", "Bev"])
        let scanned = [local[0],                                     // same id
                       Player(name: "  priya "),                      // same name, different id
                       Player(name: "Bev P"),                         // no match
                       Player(name: "Sandy")]
        let match = TableShare.match(payload(players: scanned, balances: [0, 0, 0, 0]), against: local)
        #expect(match.resolved[scanned[0].id] == local[0])
        #expect(match.resolved[scanned[1].id] == local[1])
        #expect(match.unresolved.map(\.n) == ["Bev P", "Sandy"])
    }

    @Test func idBeatsNameWhenBothCouldMatch() {
        let local = names(["Joan", "Joan"])                          // two Joans on this phone
        let scanned = [Player(id: local[1].id, name: "Joan")]
        let match = TableShare.match(payload(players: scanned, balances: [0]), against: local)
        #expect(match.resolved[scanned[0].id] == local[1])
    }

    @Test func aSharedNameIsLeftForTheUserToDecide() {
        let local = names(["Joan", "Joan"])
        let match = TableShare.match(payload(players: [Player(name: "Joan")], balances: [0]), against: local)
        #expect(match.resolved.isEmpty && match.unresolved.count == 1)
    }

    @Test func theUserCanMatchOrAddANewPlayer() {
        let local = names(["Linda", "Bev"])
        let scanned = [Player(name: "Bev P"), Player(name: "Sandy")]
        let code = payload(players: scanned, balances: [100, -100])
        let match = TableShare.match(code, against: local)
        let newPlayer: Player? = nil
        let bev: Player? = local[1]
        let result = TableShare.result(from: code, matching: match,
                                       choices: [scanned[0].id: bev, scanned[1].id: newPlayer])
        #expect(result.players[0] == local[1])                       // "Bev P" is Bev
        #expect(result.players[1] == scanned[1])                     // "Sandy" stays a new player
        #expect(result.balances == [100, -100])
    }

    @Test func settlingUpAcrossThreeTablesCombinesEachPlayer() {
        let (store, players, url) = store(["Linda", "Priya", "Joan", "Bev"])   // Linda wins 75 from the rest... see below
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let own = store.session!.totals
        let ownLinda = own.balances[0]
        // Table 2 has Bev (same person, other id) and three others; table 3 has Bev again and Linda.
        let t2 = names(["Ruth", "Carol", "Miriam", "Bev"])
        let t3 = [players[0], Player(name: "Sandy"), Player(name: "Dot"), Player(name: "bev")]
        #expect(store.addTable(payload(players: t2, balances: [300, -100, -100, -100])) == .added)
        #expect(store.addTable(payload(players: t3, balances: [-200, 400, -100, -100])) == .added)

        let totals = store.totals
        #expect(totals.players.count == 4 + 3 + 2)                    // Bev, and Linda, are each counted once
        #expect(totals.balances.reduce(0, +) == 0)                    // money is conserved
        let linda = totals.players.firstIndex { $0.id == players[0].id }!
        #expect(totals.balances[linda] == ownLinda - 200)
        let bev = totals.players.firstIndex { $0.id == players[3].id }!
        #expect(totals.balances[bev] == own.balances[3] - 100 - 100)  // all three tables
        #expect(store.session!.tableCount == 3)
        // Payments settle everyone together, and nobody is paid and pays in the same breath.
        let transfers = store.transfers
        #expect(!transfers.isEmpty)
        var net = [Int](repeating: 0, count: totals.players.count)
        for t in transfers { net[t.from] -= t.amount; net[t.to] += t.amount }
        #expect(net == totals.balances)
    }

    @Test func settlingUpAcrossFourTablesAddsEveryTable() {
        let (store, players, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let own = store.session!.totals
        let t2 = names(["Ruth", "Carol", "Miriam", "Sandy"])
        let t3 = [players[0], Player(name: "Dot"), Player(name: "Ann"), Player(name: "Lou")]
        let t4 = [players[3], players[1], Player(name: "Meg"), Player(name: "Zoe")]
        for (table, balances) in [(t2, [300, -100, -100, -100]), (t3, [-200, 400, -100, -100]), (t4, [100, 100, -100, -100])] {
            #expect(store.addTable(payload(players: table, balances: balances)) == .added)
        }
        let totals = store.totals
        #expect(store.session!.tableCount == 4)
        #expect(store.session!.tableSummaries.map(\.number) == [1, 2, 3, 4])
        #expect(totals.players.count == 4 + 4 + 3 + 2)          // Linda, Bev and Priya each counted once
        #expect(totals.balances.reduce(0, +) == 0)
        let bev = totals.players.firstIndex { $0.id == players[3].id }!
        #expect(totals.balances[bev] == own.balances[3] + 100)
        var net = [Int](repeating: 0, count: totals.players.count)
        for t in store.transfers { net[t.from] -= t.amount; net[t.to] += t.amount }
        #expect(net == totals.balances)
    }

    @Test func addedTablesSurviveRestart() throws {
        let (store, _, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let code = payload(players: names(["Ruth", "Carol", "Miriam", "Sandy"]), balances: [450, -150, -150, -150])
        store.addTable(code)
        let reloaded = GameStore(fileURL: url, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        #expect(reloaded.addedTables.map(\.id) == [code.t])
        #expect(reloaded.addTable(code) == .alreadyAdded)
    }

    @Test func tableSummariesNumberThisPhoneFirst() {
        let (store, _, url) = store(["Linda", "Priya", "Joan", "Bev"])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        store.addTable(payload(players: names(["Ruth", "Carol", "Miriam", "Sandy"]), balances: [0, 0, 0, 0], hands: 9))
        let rows = store.session!.tableSummaries
        #expect(rows.map(\.number) == [1, 2])
        #expect(rows[0].names == ["Linda", "Priya", "Joan", "Bev"] && rows[0].hands == 1)
        #expect(rows[1].names == ["Ruth", "Carol", "Miriam", "Sandy"] && rows[1].hands == 9)
    }
}
