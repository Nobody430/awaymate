import CryptoKit
import Foundation
import Security

/// The lock for access notes that an assistant stores through the connector.
///
/// This device makes a key pair. The public half goes into the sync document; the server locks a door code with it
/// the moment an assistant hands one over, so the server never keeps a readable copy. The private half stays in the
/// keychain – with iCloud Keychain on, Apple carries it to the owner's other devices, encrypted end to end.
/// (ECDH P-256 with a one-time key, HKDF-SHA256, AES-256-GCM – the server side is `seal` in server/mcp.mjs.)
enum AccessSeal {
    private static let service = "com.nobody430.skylog.accesskey"
    private static let info = Data("awaymate access v1".utf8)

    private static func base() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrSynchronizable as String: true]
    }

    /// Every private key this device holds, by its public half (base64).
    private static var keys: [String: P256.KeyAgreement.PrivateKey] {
        var query = base()
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let items = out as? [[String: Any]] else { return [:] }
        var found: [String: P256.KeyAgreement.PrivateKey] = [:]
        for item in items {
            guard let data = item[kSecValueData as String] as? Data,
                  let key = try? P256.KeyAgreement.PrivateKey(rawRepresentation: data) else { continue }
            found[key.publicKey.x963Representation.base64EncodedString()] = key
        }
        return found
    }

    private static func make() -> String? {
        let key = P256.KeyAgreement.PrivateKey()
        let name = key.publicKey.x963Representation.base64EncodedString()
        var item = base()
        item[kSecAttrAccount as String] = name
        item[kSecValueData as String] = key.rawRepresentation
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess ? name : nil
    }

    /// The public key that belongs into the sync document. `known` is the one that is there already.
    /// Only a key this device itself holds stays. Any other is replaced at once – whoever can write to the server
    /// must not be able to slip in a lock of their own. (Two devices of the same owner agree on one key as soon as
    /// iCloud Keychain has carried the keys across; until then each puts in its own.)
    static func publicKey(known: String?) -> String? {
        let mine = keys
        if let known, !known.isEmpty, mine[known] != nil { return known }
        let own = mine.keys.sorted().first ?? make()
        if let known, !known.isEmpty, let own, own != known {
            DiagLog.add("sync", "Fremdes Schloss für Zugangshinweise im Abgleich ersetzt")
        }
        // No key of this device's own (the keychain is not available right now): then no lock at all, and the server
        // refuses to take a code, rather than one this device cannot vouch for.
        return own
    }

    // What the owner already decided about (accepted or discarded), so it is not offered again; and what was
    // already announced with a notification. Only short fingerprints are kept.
    private static func mark(_ sealed: String) -> String {
        SHA256.hash(data: Data(sealed.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
    private static func list(_ key: String) -> [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func wasHandled(_ sealed: String) -> Bool { list("accessHandled").contains(mark(sealed)) }
    static func handled(_ sealed: String) {
        UserDefaults.standard.set(Array((list("accessHandled") + [mark(sealed)]).suffix(200)), forKey: "accessHandled")
    }
    /// true the first time this note is seen
    static func announce(_ sealed: String) -> Bool {
        let m = mark(sealed)
        guard !list("accessAnnounced").contains(m) else { return false }
        UserDefaults.standard.set(Array((list("accessAnnounced") + [m]).suffix(200)), forKey: "accessAnnounced")
        return true
    }

    /// Opens what the server locked. nil when no key of this device fits (then the note stays where it is).
    static func open(_ sealed: String) -> String? {
        guard let data = Data(base64Encoded: sealed), data.count >= 65 + 12 + 16 else { return nil }
        let oncePublic = Data(data.prefix(65)), rest = Data(data.dropFirst(65))
        guard let theirs = try? P256.KeyAgreement.PublicKey(x963Representation: oncePublic),
              let box = try? AES.GCM.SealedBox(combined: rest) else { return nil }
        for key in keys.values {
            guard let shared = try? key.sharedSecretFromKeyAgreement(with: theirs) else { continue }
            let secret = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: oncePublic, sharedInfo: info, outputByteCount: 32)
            if let plain = try? AES.GCM.open(box, using: secret) { return String(decoding: plain, as: UTF8.self) }
        }
        return nil
    }
}
