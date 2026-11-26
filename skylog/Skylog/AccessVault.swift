import Foundation
import Security

/// Door codes and access notes of stays. They are kept in the iPhone's keychain and never on the push server.
/// With iCloud Keychain switched on, Apple carries them to the owner's other devices, encrypted end to end.
enum AccessVault {
    private static let service = "com.nobody430.skylog.access"

    private static func base(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString,
         kSecAttrSynchronizable as String: true]
    }

    static func get(_ id: UUID) -> String? { read(id).0 }

    /// (value, sure): `sure` is false while the keychain cannot be read (phone not unlocked since it was switched on).
    /// Then nothing may be concluded from the missing value.
    static func read(_ id: UUID) -> (String?, Bool) {
        var query = base(id)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecSuccess, let data = out as? Data { return (String(data: data, encoding: .utf8), true) }
        return (nil, status == errSecItemNotFound)
    }

    /// nil or an empty text removes the entry.
    static func set(_ text: String?, for id: UUID) {
        SecItemDelete(base(id) as CFDictionary)
        guard let text, !text.isEmpty, let data = text.data(using: .utf8) else { return }
        var item = base(id)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    /// Stays this device has seen an entry for: an entry that is gone later was removed on another device.
    static var known: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "accessVaultIDs") ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: "accessVaultIDs") }
    }
}
