import Foundation
import Testing
@testable import MahjongCompanion

@MainActor
@Suite("Send the book")
struct BookTests {
    private struct Phone {
        let store: GameStore
        let clock: TestClock
        let url: URL
    }

    private func phone() -> Phone {
        let clock = TestClock()
        let url = tempLibraryURL()
        return Phone(store: GameStore(fileURL: url, now: { clock.date }), clock: clock, url: url)
    }

    private let crew = ["Linda", "Priya", "Joan", "Bev"]

    /// Plays and ends a session where seat `winner` wins one hand.
    @discardableResult
    private func play(_ phone: Phone, winner: Int, end: Bool = true) -> UUID {
        let store = phone.store
        let members = crew.compactMap { store.addCrewMember(name: $0) }
        store.startSession()
        store.startPlaying(names: crew, settings: GameSettings(), players: members.map(\.player))
        store.record(.win(winner: winner, source: .selfPick, value: 25, jokers: .withJokers))
        let id = store.session!.id
        if end { store.endSession() }
        phone.clock.advance(hours: 30)
        return id
    }

    private func clean(_ phones: Phone...) {
        for p in phones { try? FileManager.default.removeItem(at: p.url.deletingLastPathComponent()) }
    }

    @Test func theBookRoundTripsThroughAFile() throws {
        let a = phone(); defer { clean(a) }
        play(a, winner: 2)
        a.store.setPaid(true, a.store.stillOwed()[0].payments[0])
        a.store.setOwnerName("Priya")
        let book = a.store.makeBook()
        let data = try book.fileData()
        #expect(try Book.read(data) == book)
        #expect(data.count < 6_000)                                   // small enough to text
        #expect(book.sessions.count == 1 && book.crew.count == 4 && book.paidPayments.count == 1)
        #expect(book.sender == "Priya" && book.fileName.hasSuffix(".mahjongbook"))
    }

    @Test func nonsenseIsNotABook() {
        #expect(throws: BookError.notABook) { try Book.read(Data("hello".utf8)) }
    }

    @Test func aSessionStillBeingPlayedIsLeftOutOfTheBook() {
        let a = phone(); defer { clean(a) }
        play(a, winner: 0)
        play(a, winner: 1, end: false)
        #expect(a.store.makeBook().sessions.count == 1)
    }

    @Test func mergingAddsNewSessionsPlayersAndTicks() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        let book = a.store.makeBook()
        let summary = b.store.summary(of: book)
        #expect(summary.newSessions == 1 && summary.newPlayers.sorted() == crew.sorted())
        #expect(summary.owedCount == 3 && summary.owedTotal == 150)
        b.store.receive(book)
        #expect(b.store.library.sessions.count == 1)
        #expect(b.store.crew.count == 4)
        #expect(b.store.owedSummary.count == 3)
    }

    @Test func mergingWorksBothWaysAndSendingBackAfterNewSessions() throws {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        b.store.receive(a.store.makeBook())                           // book goes out
        let second = play(b, winner: 1)                               // the stand-in plays a session
        let back = try Book.read(try b.store.makeBook().fileData())   // and sends it back
        let summary = a.store.summary(of: back)
        #expect(summary.newSessions == 1 && summary.newPlayers.isEmpty)
        a.store.receive(back)
        #expect(a.store.library.sessions.count == 2)
        #expect(a.store.library.sessions.contains { $0.id == second })
        // And the two books now agree: sending again changes nothing.
        #expect(b.store.summary(of: a.store.makeBook()).isEmpty)
        #expect(a.store.summary(of: b.store.makeBook()).isEmpty)
    }

    @Test func aTickOnEitherPhoneStaysTicked() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        b.store.receive(a.store.makeBook())
        let owed = a.store.stillOwed().flatMap(\.payments)
        a.store.setPaid(true, owed[0])                                // ticked on A only
        b.store.setPaid(true, owed[1])                                // another ticked on B only
        let toB = b.store.summary(of: a.store.makeBook())
        #expect(toB.newlyPaid == 1 && toB.owedCount == 1)
        b.store.receive(a.store.makeBook())
        a.store.receive(b.store.makeBook())
        #expect(a.store.owedSummary.count == 1 && b.store.owedSummary.count == 1)
        #expect(Set(a.store.library.paidPayments ?? []) == Set(b.store.library.paidPayments ?? []))
        // Nothing is ever unticked by a book that doesn't have the tick.
        let stale = Book(from: Library(sessions: a.store.library.sessions, crew: a.store.library.crew), at: Date())
        a.store.receive(stale)
        #expect((a.store.library.paidPayments ?? []).count == 2)
    }

    @Test func theMostRecentlyChangedCopyOfASessionWins() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        let id = play(a, winner: 2)
        b.store.receive(a.store.makeBook())
        // B's copy is changed later (an added table), so it wins on A, and A's older copy does not win on B.
        var newer = b.store.library.sessions[0]
        newer.addedTables = [TableResult(id: UUID(), endedAt: b.clock.date, players: [Player(name: "Ruth")],
                                         balances: [0], wins: [0], handCount: 4)]
        newer.modifiedAt = b.clock.date.addingTimeInterval(3_600)
        b.store.library.sessions[0] = newer
        let summary = a.store.summary(of: b.store.makeBook())
        #expect(summary.updatedSessions == 1 && summary.newSessions == 0)
        a.store.receive(b.store.makeBook())
        #expect(a.store.library.sessions.first { $0.id == id }?.addedTables?.count == 1)
        #expect(b.store.summary(of: a.store.makeBook()).isEmpty)
        #expect(a.store.library.sessions.count == 1)                  // matched by id, not duplicated
    }

    @Test func aRenameOrHouseRulesChangeKeepsTheLatest() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        b.store.receive(a.store.makeBook())
        b.clock.advance(hours: 1)
        let bev = b.store.crew.first { $0.name == "Bev" }!
        b.store.renameCrewMember(bev.id, to: "Beverly")
        var rules = GameSettings(); rules.lossLimit = 1000; rules.hotWall = true
        b.store.library.houseRules = rules
        b.store.library.houseRulesChangedAt = b.clock.date
        let book = b.store.makeBook()
        #expect(a.store.summary(of: book).renamedPlayers == 1 && a.store.summary(of: book).rulesUpdated)
        a.store.receive(book)
        #expect(a.store.crew.contains { $0.name == "Beverly" })
        #expect(a.store.library.houseRules == rules)
        // An older book does not undo it.
        var older = book
        older.houseRulesChangedAt = Date(timeIntervalSince1970: 0)
        older.houseRules = GameSettings()
        older.crew = older.crew.map { var m = $0; if m.id == bev.id { m.name = "Bev"; m.modifiedAt = Date(timeIntervalSince1970: 0) }; return m }
        a.store.receive(older)
        #expect(a.store.crew.contains { $0.name == "Beverly" } && a.store.library.houseRules == rules)
    }

    @Test func nothingNewMeansNothingChanges() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        b.store.receive(a.store.makeBook())
        let before = b.store.library
        let summary = b.store.receive(a.store.makeBook())
        #expect(summary.isEmpty)
        #expect(b.store.library == before)
    }

    @Test func nothingOnThisPhoneIsEverDeleted() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        let mine = play(b, winner: 0)
        b.store.receive(a.store.makeBook())
        #expect(b.store.library.sessions.count == 2)
        #expect(b.store.library.sessions.contains { $0.id == mine })
        b.store.receive(Book(from: Library(), at: Date()))            // an empty book removes nothing
        #expect(b.store.library.sessions.count == 2 && b.store.crew.count >= 4)
    }

    @Test func aSessionInProgressHereIsLeftUntouched() {
        let a = phone(), b = phone(); defer { clean(a, b) }
        play(a, winner: 2)
        let runningID = play(b, winner: 1, end: false)
        let before = b.store.library.sessions.first { $0.id == runningID }!
        // A book that holds a finished copy of the very same session id, plus a new one.
        var clash = a.store.library.sessions[0]
        clash.id = runningID
        clash.modifiedAt = Date().addingTimeInterval(1_000_000)
        var book = a.store.makeBook()
        book.sessions.append(clash)
        b.store.receive(book)
        #expect(b.store.session?.id == runningID && b.store.library.currentSessionID == runningID)
        let after = b.store.library.sessions.first { $0.id == runningID }!
        #expect(after.lineUps == before.lineUps && after.endedAt == nil && after.startedAt == before.startedAt)
        #expect(b.store.library.sessions.count == 2)                  // the other session still came in
        #expect(b.store.session?.isRunning == true)
    }

    @Test func aFreePhoneCannotOpenABook() {
        // Opening a book needs the full version: free phones are sent to the paywall.
        let free = Access.sample(full: false)
        #expect(BookInbox.canOpen(access: free) == false)
        #expect(BookInbox.canOpen(access: Access.sample(full: true)) == true)
    }
}
