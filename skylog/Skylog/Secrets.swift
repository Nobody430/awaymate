import Foundation
import Security
import SwiftUI

/// Keys, the server password, the invitation code and the health profile. They live in the iPhone's keychain, not
/// in the app's ordinary settings file. Everything else asked for here is passed on to the ordinary settings, so
/// callers need not know which is which.
enum Secrets {
    static let names: Set<String> = ["apiKey", "flightawareKey", "anthropicKey", "openaiKey", "pushServerToken",
                                     "inviteCode", "aboutMe", "travelQuiz", "personalPacking", "claimantData", "relayPass"]
    private static let service = "com.nobody430.skylog.secrets"
    private static let lock = NSLock()
    private static var cache: [String: String] = [:]
    private static var waiting: [String: String] = [:]

    /// Writes what could not be written before.
    static func flush() {
        lock.lock(); let open = waiting; lock.unlock()
        for (key, value) in open where write(value, key) {
            UserDefaults.standard.removeObject(forKey: key)
            lock.lock(); if waiting[key] == value { waiting[key] = nil }; lock.unlock()
        }
    }

    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }

    /// (value, sure): `sure` is false while the keychain cannot be read (phone not unlocked since it was switched on).
    private static func read(_ key: String) -> (String?, Bool) {
        var query = base(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecSuccess, let data = out as? Data { return (String(data: data, encoding: .utf8), true) }
        return (nil, status == errSecItemNotFound)
    }

    private static func write(_ value: String, _ key: String) -> Bool {
        SecItemDelete(base(key) as CFDictionary)
        guard !value.isEmpty else { return true }
        var item = base(key)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    /// false while the keychain cannot be read (phone not unlocked since it was switched on): an empty answer then
    /// does not mean "there is none".
    static func readable(_ key: String) -> Bool { read(key).1 }

    static func get(_ key: String) -> String {
        guard names.contains(key) else { return UserDefaults.standard.string(forKey: key) ?? "" }
        lock.lock()
        if let known = cache[key] { lock.unlock(); return known }
        lock.unlock()
        let (kept, sure) = read(key)
        // what an older build left in the settings file counts until it has been moved over
        let value = kept ?? UserDefaults.standard.string(forKey: key) ?? ""
        if sure { lock.lock(); cache[key] = value; lock.unlock() }
        return value
    }

    static func set(_ value: String, for key: String) {
        guard names.contains(key) else { UserDefaults.standard.set(value, forKey: key); return }
        // Never into the settings file. If the keychain does not take it right now (phone not unlocked since it was
        // switched on), the value waits in memory and is written at the next chance.
        if write(value, key) {
            UserDefaults.standard.removeObject(forKey: key)
            lock.lock(); cache[key] = value; waiting[key] = nil; lock.unlock()
        } else {
            lock.lock(); cache[key] = value; waiting[key] = value; lock.unlock()
            DiagLog.add("schluesselbund", "\(key) konnte gerade nicht gespeichert werden – wird wiederholt")
        }
        DispatchQueue.main.async { SecretBox.shared.tick += 1 }
    }

    /// Moves what an older build kept in the settings file into the keychain. A value leaves the settings file only
    /// once the keychain has given it back unchanged.
    static func migrate() {
        flush()
        let d = UserDefaults.standard
        for key in names {
            guard let old = d.string(forKey: key) else { continue }
            // an empty entry holds nothing to move; it only made the diagnosis report an old copy
            if old.isEmpty { d.removeObject(forKey: key); continue }
            if write(old, key), read(key).0 == old {
                d.removeObject(forKey: key)
                lock.lock(); cache[key] = old; lock.unlock()
            }
        }
    }
}

/// Tells views that a secret changed.
final class SecretBox: ObservableObject {
    static let shared = SecretBox()
    @Published var tick = 0
}

/// Like @AppStorage, for a value that is kept in the keychain.
@propertyWrapper
struct Secret: DynamicProperty {
    @ObservedObject private var box = SecretBox.shared
    private let key: String

    init(wrappedValue: String = "", _ key: String) { self.key = key }

    var wrappedValue: String {
        get { Secrets.get(key) }
        nonmutating set { Secrets.set(newValue, for: key); box.tick += 1 }
    }

    var projectedValue: Binding<String> {
        Binding(get: { Secrets.get(key) }, set: { Secrets.set($0, for: key); box.tick += 1 })
    }
}
