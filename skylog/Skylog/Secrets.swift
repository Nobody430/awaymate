import Foundation
import SwiftUI

/// Keys, the server password, the invitation code and the health profile. They live in the iPhone's keychain, not
/// in the app's ordinary settings file. Everything else asked for here is passed on to the ordinary settings, so
/// callers need not know which is which.
enum Secrets {
    static let names: Set<String> = ["apiKey", "flightawareKey", "anthropicKey", "openaiKey", "pushServerToken",
                                     "inviteCode", "aboutMe", "travelQuiz", "personalPacking", "claimantData", "relayPass"]
    private static let service = "com.nobody430.skylog.secrets"
    private static let lock = NSRecursiveLock()
    private static var cache: [String: String] = [:]

    /// False when locked: a missing answer does not mean the item was deleted.
    static func readable(_ key: String) -> Bool { Keychain.read(key, namespace: service).1 }

    static func get(_ key: String) -> String {
        guard names.contains(key) else { return UserDefaults.standard.string(forKey: key) ?? "" }
        lock.lock(); defer { lock.unlock() }
        if let known = cache[key] { return known }
        let (kept, sure) = Keychain.read(key, namespace: service)
        guard sure else { return "" }
        let value = kept ?? UserDefaults.standard.string(forKey: key) ?? ""
        cache[key] = value
        return value
    }

    /// Only confirmed writes reach the cache. Never apply an unconfirmed change later to another account.
    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        guard names.contains(key) else { UserDefaults.standard.set(value, forKey: key); return true }
        lock.lock(); defer { lock.unlock() }
        guard Keychain.set(value.isEmpty ? nil : value, for: key, namespace: service) else {
            cache[key] = nil
            return false
        }
        UserDefaults.standard.removeObject(forKey: key)
        cache[key] = value
        DispatchQueue.main.async { SecretBox.shared.tick += 1 }
        return true
    }

    /// Retry legacy migration on unlock. A confirmed newer value wins over a stale settings copy.
    static func migrate() {
        lock.lock(); defer { lock.unlock() }
        let d = UserDefaults.standard
        for key in names {
            guard let old = d.string(forKey: key) else { continue }
            if old.isEmpty { d.removeObject(forKey: key); continue }
            let (stored, sure) = Keychain.read(key, namespace: service)
            guard sure, stored != nil || Keychain.set(old, for: key, namespace: service) else { continue }
            cache[key] = stored ?? old
            d.removeObject(forKey: key)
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
