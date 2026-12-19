import Foundation
import Observation
import StoreKit

/// What this phone may do: the free allowance, and whether the full version is owned.
/// Screens ask this before offering anything paid, and open the paywall when the answer is no.
@Observable
final class Access {
    /// The free sessions each Apple ID gets.
    static let freeSessions = FreeAllowance.sessions

    /// Whether the full version is owned (bought, restored, or shared by family).
    private(set) var isFull: Bool
    /// Free sessions used so far.
    private(set) var freeSessionsUsed: Int
    /// The price from StoreKit, e.g. "$4.99". `nil` until it has loaded.
    private(set) var priceText: String?
    /// Set while a purchase or restore is in progress.
    private(set) var isWorking = false
    /// A message to show on the paywall after a failed purchase or restore.
    private(set) var problem: String?
    /// The paywall is showing.
    var paywallShowing = false

    @ObservationIgnored private let allowance: FreeAllowance
    @ObservationIgnored private let purchases: Purchases?

    /// - Parameter purchases: pass `nil` (tests, previews) to never talk to the App Store.
    init(allowance: FreeAllowance = FreeAllowance(), purchases: Purchases? = Purchases(),
         isFull: Bool? = nil) {
        self.allowance = allowance
        self.purchases = purchases
        self.isFull = Self.effective(isFull ?? purchases?.cachedEntitlement ?? false)
        self.freeSessionsUsed = allowance.used
        purchases?.onChange = { [weak self] owned in self?.entitlementChanged(owned) }
    }

    // MARK: Asking

    var freeSessionsLeft: Int { max(0, Self.freeSessions - freeSessionsUsed) }

    /// A session can start if the full version is owned or a free one is left.
    var canStartSession: Bool { isFull || freeSessionsLeft > 0 }

    // Free phones get everything except two things: more than two sessions (above),
    // and sending or receiving the book.
    var canUseBook: Bool { isFull }

    /// "1 of 2 free sessions left"
    var allowanceText: String {
        "\(freeSessionsLeft) of \(Self.freeSessions) free session\(Self.freeSessions == 1 ? "" : "s") left"
    }

    // MARK: Free sessions

    /// A session reached its third hand: it counts against the allowance (full version: it doesn't).
    func sessionReachedThirdHand() {
        guard !isFull else { return }
        allowance.countOneSession()
        freeSessionsUsed = allowance.used
    }

    /// Opens the paywall. Call it when someone reaches a paid feature, never mid-hand.
    func requestPaywall() {
        problem = nil
        paywallShowing = true
    }

    // MARK: StoreKit

    /// At launch and on every return to the foreground.
    func refresh() async {
        freeSessionsUsed = allowance.used
        guard let purchases else { return }
        await purchases.refreshEntitlements()
        if priceText == nil { priceText = await purchases.loadPrice() }
    }

    func buy() async {
        guard let purchases, !isWorking else { return }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        switch await purchases.purchase() {
        case .success, .cancelled: break
        case .pending: problem = "Your purchase is waiting for approval."
        case .failed(let message): problem = message
        }
    }

    func restore() async {
        guard let purchases, !isWorking else { return }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        await purchases.restore()
        if !isFull { problem = "No purchase to restore for this Apple ID." }
    }

    /// What the purchase says. Debug builds can pretend the full version is owned (Settings > Testing).
    private static func effective(_ owned: Bool) -> Bool {
        #if DEBUG
        return owned || DebugTools.pretendPaid
        #else
        return owned
        #endif
    }

    fileprivate func entitlementChanged(_ owned: Bool) {
        isFull = Self.effective(owned)
        if owned { paywallShowing = false }
    }

    /// For tests and previews.
    func setEntitled(_ owned: Bool) { entitlementChanged(owned) }

    #if DEBUG
    /// Debug builds only: forgets the free session count, the purchase state and "Pretend paid".
    func debugWipe() {
        allowance.debugReset()
        freeSessionsUsed = allowance.used
        DebugTools.wipePurchaseState()
        isFull = false
        paywallShowing = false
    }

    /// Settings > Testing: act as if the full version is (or isn't) owned. Turning it off goes back
    /// to what the App Store last said.
    func debugSetPretendPaid(_ on: Bool) {
        DebugTools.pretendPaid = on
        isFull = Self.effective(purchases?.cachedEntitlement ?? false)
    }

    /// Settings > Testing: 0, 1 or 2 free sessions used.
    func debugSetFreeSessionsUsed(_ count: Int) {
        allowance.debugSet(min(max(count, 0), Self.freeSessions))
        freeSessionsUsed = allowance.used
    }
    #endif
}

// MARK: - StoreKit 2

/// The one non-consumable, "Full version": `<bundle id>.full`.
final class Purchases {
    enum Outcome: Equatable {
        case success, cancelled, pending
        case failed(String)
    }

    /// `<bundle id>.full`. The price is set in App Store Connect, not here.
    static var productID: String { (Bundle.main.bundleIdentifier ?? "com.mahjtally.app") + ".full" }

    static let cacheKey = "fullVersionOwned"

    var onChange: ((Bool) -> Void)?
    private var updates: Task<Void, Never>?
    private var product: Product?

    init() {
        // Purchases made elsewhere (family sharing, another device, Ask to Buy) arrive here.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
    }

    deinit { updates?.cancel() }

    /// The last answer, so the first screen doesn't flash locked while StoreKit wakes up.
    var cachedEntitlement: Bool? {
        UserDefaults.standard.object(forKey: Self.cacheKey) as? Bool
    }

    func refreshEntitlements() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        UserDefaults.standard.set(owned, forKey: Self.cacheKey)
        onChange?(owned)
    }

    func loadPrice() async -> String? {
        if product == nil {
            product = try? await Product.products(for: [Self.productID]).first
        }
        return product?.displayPrice
    }

    func purchase() async -> Outcome {
        if product == nil { _ = await loadPrice() }
        guard let product else { return .failed("The App Store can\u{2019}t be reached right now.") }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else {
                    return .failed("The purchase couldn\u{2019}t be verified.")
                }
                await transaction.finish()
                await refreshEntitlements()
                return .success
            case .userCancelled: return .cancelled
            case .pending: return .pending
            @unknown default: return .failed("Something went wrong.")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func restore() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }
}

extension Access {
    /// For previews and tests: never talks to the App Store or iCloud.
    static func sample(full: Bool = false, used: Int = 1) -> Access {
        Access(allowance: FreeAllowance(primary: MemoryCount(used), fallback: MemoryCount(used)),
               purchases: nil, isFull: full)
    }
}
