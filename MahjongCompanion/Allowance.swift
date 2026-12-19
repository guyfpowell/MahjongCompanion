import Foundation
import Security

// MARK: - Where the count is kept

/// A place that remembers one whole number.
protocol CountBacking: AnyObject {
    func read() -> Int
    func write(_ value: Int)
}

/// iCloud key-value storage: follows the Apple ID across devices and reinstalls.
final class CloudCount: CountBacking {
    private let key: String
    private let store: NSUbiquitousKeyValueStore

    init(key: String = "freeSessionsUsed", store: NSUbiquitousKeyValueStore = .default) {
        self.key = key
        self.store = store
    }

    func read() -> Int { Int(store.longLong(forKey: key)) }

    func write(_ value: Int) {
        store.set(Int64(value), forKey: key)
        store.synchronize()
    }
}

/// The Keychain survives deleting the app, so it backs up the iCloud copy.
final class KeychainCount: CountBacking {
    private let service: String
    private let account: String

    init(service: String = "app.freeAllowance", account: String = "freeSessionsUsed") {
        self.service = service
        self.account = account
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func read() -> Int {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let text = String(data: data, encoding: .utf8),
              let value = Int(text) else { return 0 }
        return value
    }

    func write(_ value: Int) {
        let data = Data(String(value).utf8)
        let update = [kSecValueData as String: data]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    func delete() { SecItemDelete(query as CFDictionary) }
}

// MARK: - The free allowance

/// How many free sessions this Apple ID has used. Kept in iCloud key-value storage with a
/// Keychain copy as a fallback; the higher of the two counts, and the count never goes down.
final class FreeAllowance {
    /// Free sessions per Apple ID.
    static let sessions = 2

    private let primary: CountBacking
    private let fallback: CountBacking

    init(primary: CountBacking = CloudCount(), fallback: CountBacking = KeychainCount()) {
        self.primary = primary
        self.fallback = fallback
    }

    /// The higher of the two copies.
    var used: Int { max(primary.read(), fallback.read()) }

    var left: Int { max(0, Self.sessions - used) }

    /// Notes one more session used. Both copies are brought up to the new count.
    @discardableResult
    func countOneSession() -> Int {
        let next = used + 1
        store(next)
        return next
    }

    /// Raises both copies to at least `value`. A lower value changes nothing.
    func raise(to value: Int) {
        guard value > used || primary.read() != fallback.read() else { return }
        store(max(value, used))
    }

    private func store(_ value: Int) {
        primary.write(max(value, primary.read()))
        fallback.write(max(value, fallback.read()))
    }

    #if DEBUG
    /// Debug builds only (Settings > Testing): the one way the count goes down.
    func debugReset() { debugSet(0) }

    func debugSet(_ value: Int) {
        primary.write(value)
        fallback.write(value)
    }
    #endif
}

/// A count that lives only in memory, for previews and tests.
final class MemoryCount: CountBacking {
    private var value: Int
    init(_ value: Int = 0) { self.value = value }
    func read() -> Int { value }
    func write(_ value: Int) { self.value = value }
}
