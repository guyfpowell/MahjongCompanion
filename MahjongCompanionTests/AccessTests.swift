import Foundation
import Testing
@testable import MahjongCompanion

@MainActor
@Suite("Free allowance")
struct AllowanceTests {
    @Test func startsAtNothingUsed() {
        let allowance = FreeAllowance(primary: MemoryCount(), fallback: MemoryCount())
        #expect(allowance.used == 0)
        #expect(allowance.left == 2)
    }

    @Test func theHigherOfTheTwoCopiesCounts() {
        #expect(FreeAllowance(primary: MemoryCount(1), fallback: MemoryCount(2)).used == 2)
        #expect(FreeAllowance(primary: MemoryCount(2), fallback: MemoryCount(0)).used == 2)
        // iCloud empty (new device, signed out) but the Keychain remembers.
        #expect(FreeAllowance(primary: MemoryCount(0), fallback: MemoryCount(1)).left == 1)
    }

    @Test func countingBringsBothCopiesUp() {
        let cloud = MemoryCount(0), keychain = MemoryCount(1)
        let allowance = FreeAllowance(primary: cloud, fallback: keychain)
        allowance.countOneSession()
        #expect(cloud.read() == 2 && keychain.read() == 2)
        #expect(allowance.left == 0)
    }

    @Test func theCountNeverGoesDown() {
        let cloud = MemoryCount(2), keychain = MemoryCount(2)
        let allowance = FreeAllowance(primary: cloud, fallback: keychain)
        allowance.raise(to: 1)
        #expect(allowance.used == 2 && cloud.read() == 2 && keychain.read() == 2)
        allowance.raise(to: 0)
        #expect(allowance.used == 2)
    }

    @Test func raisingHealsACopyThatFellBehind() {
        let cloud = MemoryCount(0), keychain = MemoryCount(2)
        let allowance = FreeAllowance(primary: cloud, fallback: keychain)
        allowance.raise(to: 0)
        #expect(cloud.read() == 2)
    }

    @Test func leftNeverGoesBelowZero() {
        #expect(FreeAllowance(primary: MemoryCount(5), fallback: MemoryCount(5)).left == 0)
    }

    @Test func theKeychainCopyRoundTrips() {
        let keychain = KeychainCount(service: "tests.\(UUID().uuidString)", account: "count")
        defer { keychain.delete() }
        #expect(keychain.read() == 0)
        keychain.write(1)
        #expect(keychain.read() == 1)
        keychain.write(2)
        #expect(keychain.read() == 2)
    }
}

@MainActor
@Suite("Access and the paywall")
struct AccessTests {
    @Test func twoFreeSessionsThenThePaywall() {
        let access = Access.sample(used: 0)
        #expect(access.canStartSession && access.freeSessionsLeft == 2)
        #expect(access.allowanceText == "2 of 2 free sessions left")
        access.sessionReachedThirdHand()
        #expect(access.canStartSession && access.allowanceText == "1 of 2 free sessions left")
        access.sessionReachedThirdHand()
        #expect(!access.canStartSession)
    }

    @Test func theFullVersionNeverRunsOut() {
        let access = Access.sample(full: true, used: 2)
        #expect(access.canStartSession)
        access.sessionReachedThirdHand()                       // not counted when the full version is owned
        #expect(access.freeSessionsUsed == 2)
    }

    @Test func buyingClosesThePaywall() {
        let access = Access.sample()
        access.requestPaywall()
        #expect(access.paywallShowing)
        access.setEntitled(true)
        #expect(access.isFull && !access.paywallShowing)
    }

    @Test func losingTheEntitlementLocksAgain() {
        let access = Access.sample(full: true)
        access.setEntitled(false)
        #expect(!access.isFull)
    }

    @Test func theProductIsTheBundleIdWithFull() {
        #expect(Purchases.productID == (Bundle.main.bundleIdentifier ?? "") + ".full")
        #expect(Purchases.productID.hasSuffix(".full"))
    }

    @Test func theCountSurvivesAcrossAccessObjects() {
        let cloud = MemoryCount(), keychain = MemoryCount()
        let first = Access(allowance: FreeAllowance(primary: cloud, fallback: keychain), purchases: nil, isFull: false)
        first.sessionReachedThirdHand()
        let second = Access(allowance: FreeAllowance(primary: cloud, fallback: keychain), purchases: nil, isFull: false)
        #expect(second.freeSessionsUsed == 1)
    }

    #if DEBUG
    @Test func resetEverythingIsTheOnlyWayBack() {
        let access = Access.sample(used: 2)
        access.debugWipe()
        #expect(access.freeSessionsUsed == 0 && access.canStartSession)
    }
    #endif
}

@MainActor
@Suite("A session counts at its third hand")
struct ThirdHandTests {
    @Test func notWhenItStartsOrAfterTwoHands() {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url)
        var counted = 0
        store.onThirdHand = { _ in counted += 1 }
        store.startSession()
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        #expect(counted == 0)
        store.record(.wallGame)
        store.record(.wallGame)
        #expect(counted == 0)
    }

    @Test func onceWhenTheThirdHandIsRecorded() {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url)
        var counted = 0
        store.onThirdHand = { _ in counted += 1 }
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        for _ in 0..<3 { store.record(.wallGame) }
        #expect(counted == 1)
        store.record(.wallGame)
        store.record(.wallGame)
        #expect(counted == 1)                                    // never twice for one session
    }

    @Test func aProblemThatDoesNotEndTheHandIsNotAHand() {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url)
        var counted = 0
        store.onThirdHand = { _ in counted += 1 }
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        store.record(.wallGame)
        store.record(.wallGame)
        store.record(.markedDead(player: 1))
        store.record(.wrongChallenge(by: 0, to: 1))
        #expect(counted == 0)
        store.record(.wallGame)
        #expect(counted == 1)
    }

    @Test func handsInLaterLineUpsCountTowardsTheSameSession() {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url)
        var counted = 0
        store.onThirdHand = { _ in counted += 1 }
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        store.record(.wallGame)
        store.record(.wallGame)
        store.changePlayers()
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        store.record(.wallGame)
        #expect(counted == 1)
    }

    @Test func aRelaunchDoesNotCountItAgain() {
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url)
        store.startPlaying(names: GameStore.sampleNames, settings: GameSettings())
        for _ in 0..<3 { store.record(.wallGame) }

        let again = GameStore(fileURL: url)
        var counted = 0
        again.onThirdHand = { _ in counted += 1 }
        again.record(.wallGame)
        #expect(counted == 0)
    }

    @Test func aSessionFromBeforeThisVersionIsCountedWhenItGetsItsThirdHandToo() throws {
        // An old save with two hands in it. One more hand makes three.
        let url = tempLibraryURL(named: "game.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeFile(#"{"playerNames":["Linda","Priya","Joan","Bev"],"settings":{"lossLimit":500,"jokerlessDoubles":true,"hotWall":false},"events":[{"wallGame":{}},{"wallGame":{}}],"inProgress":true}"#,
                      to: url)
        let store = GameStore(fileURL: url)
        var counted = 0
        store.onThirdHand = { _ in counted += 1 }
        store.record(.wallGame)
        #expect(counted == 1)
    }

    // MARK: What free phones can and can't do

    @Test func freePhonesLoseOnlyTheBookTablesAndASessionsBeyondTwo() {
        let free = Access.sample(full: false, used: 0)
        #expect(free.canStartSession)
        #expect(!free.canUseBook)
        let full = Access.sample(full: true)
        #expect(full.canUseBook && full.canStartSession)
    }

    @Test func afterTwoSessionsOnlyStartingANewOneIsBlocked() {
        let used = Access.sample(full: false, used: 2)
        #expect(!used.canStartSession)                              // "Start a session" opens the paywall
        used.requestPaywall()
        #expect(used.paywallShowing)
    }

    @Test func aFreePhoneIsSentToThePaywallForTheBook() {
        let free = Access.sample(full: false, used: 0)
        let inbox = BookInbox()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("x.mahjongbook")
        try? Data("x".utf8).write(to: url)
        inbox.open(url, access: free)
        #expect(free.paywallShowing && inbox.pending == nil && inbox.problem == nil)
    }

    @Test func freePhonesKeepCrewHistoryStandingsAndPaymentsAfterTheirTwoSessions() {
        let clock = TestClock()
        let url = tempLibraryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = GameStore(fileURL: url, now: { clock.date })
        let access = Access.sample(full: false, used: 2)
        let crew = ["Linda", "Priya", "Joan", "Bev"].compactMap { store.addCrewMember(name: $0) }
        store.startSession()
        store.startPlaying(names: crew.map(\.name), settings: GameSettings(), players: crew.map(\.player))
        store.record(.win(winner: 2, source: .selfPick, value: 25, jokers: .withJokers))
        store.endSession()
        #expect(!access.canStartSession)
        // None of these look at the purchase: crew, History, Still owed, ticks and Standings all work.
        #expect(store.crew.count == 4)
        #expect(store.endedSessions.count == 1)
        let owed = store.stillOwed().flatMap(\.payments)
        #expect(owed.count == 3)
        store.setPaid(true, owed[0])
        #expect(store.owedSummary.count == 2)
        #expect(!store.standings(for: .allTime).isEmpty)
    }

    // MARK: Testing tools (debug builds)

    @Test func pretendPaidSwitchesBetweenFreeAndFull() {
        defer { DebugTools.pretendPaid = false }
        let access = Access.sample(full: false, used: 0)
        #expect(!access.isFull && !access.canUseBook)
        access.debugSetPretendPaid(true)
        #expect(access.isFull && access.canUseBook)
        access.debugSetPretendPaid(false)
        #expect(!access.isFull && !access.canUseBook)
    }

    @Test func freeSessionsUsedCanBeSetToZeroOneOrTwo() {
        let access = Access.sample(full: false, used: 0)
        for count in [2, 1, 0, 2] {
            access.debugSetFreeSessionsUsed(count)
            #expect(access.freeSessionsUsed == count)
            #expect(access.canStartSession == (count < 2))
        }
        access.debugSetFreeSessionsUsed(9)
        #expect(access.freeSessionsUsed == 2)                       // never more than the allowance
    }

    @Test func theWipeClearsTheCountPurchaseStateAndPretendPaid() {
        let access = Access.sample(full: false, used: 2)
        DebugTools.pretendPaid = true
        access.debugWipe()
        #expect(access.freeSessionsUsed == 0 && !access.isFull && DebugTools.pretendPaid == false)
    }
}
