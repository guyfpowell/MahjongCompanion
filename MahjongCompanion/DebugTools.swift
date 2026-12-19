#if DEBUG
import Foundation

/// Testing tools. This whole file is compiled out of release builds.
enum DebugTools {
    private static let pretendPaidKey = "debug.pretendPaid"

    /// "Pretend paid" in Settings > Testing.
    static var pretendPaid: Bool {
        get { UserDefaults.standard.bool(forKey: pretendPaidKey) }
        set { UserDefaults.standard.set(newValue, forKey: pretendPaidKey) }
    }

    /// The "Fresh start" scheme sets FRESH_START=1 for the run.
    static var freshStartRequested: Bool {
        ProcessInfo.processInfo.environment["FRESH_START"] == "1"
    }

    /// Forgets the last purchase answer and "Pretend paid". The App Store's own record of a test
    /// purchase can't be erased from here (Xcode: Debug > StoreKit > Manage Transactions).
    static func wipePurchaseState() {
        UserDefaults.standard.removeObject(forKey: Purchases.cacheKey)
        UserDefaults.standard.removeObject(forKey: pretendPaidKey)
    }

    /// Everything a new install wouldn't have: saved games, the free session count in the Keychain
    /// and iCloud key-value storage, and purchase state. Runs before anything is loaded.
    static func wipeOnLaunch() {
        if let folder = GameStore.defaultFileURL?.deletingLastPathComponent() {
            try? FileManager.default.removeItem(at: folder)
        }
        FreeAllowance().debugReset()
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        wipePurchaseState()
    }
}
#endif
