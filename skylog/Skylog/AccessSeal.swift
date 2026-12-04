import CryptoKit
import Foundation
import Security

/// The lock for access notes that did not come from the owner: one an assistant stores through the connector, and
/// one a mail brings. Neither counts until the owner has seen it on the stay's page and said yes.
///
/// This device makes a key pair. The public half goes into the sync document; the server locks a door code with it
/// the moment an assistant hands one over, so the server never keeps a readable copy. The private half stays in the
/// keychain – with iCloud Keychain on, Apple carries it to the owner's other devices, encrypted end to end.
/// (ECDH P-256 with a one-time key, HKDF-SHA256, AES-256-GCM – the server side is `seal` in server/mcp.mjs.)
enum AccessSeal {
    private static let service = "com.nobody430.skylog.accesskey"
    private static let info = Data("awaymate access v1".utf8)
    /// What the app itself locks after reading a mail carries another label than what the server locks for an
    /// assistant: the page can then say where a note came from, and neither can pass for the other.
    private static let mailInfo = Data("awaymate access v1 mail".utf8)

    enum Origin { case assistant, mail }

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
    static func open(_ sealed: String) -> String? { read(sealed)?.text }

    /// Opens a locked note and says where it came from. nil when no key of this device fits.
    static func read(_ sealed: String) -> (text: String, origin: Origin)? {
        guard let data = Data(base64Encoded: sealed), data.count >= 65 + 12 + 16 else { return nil }
        let oncePublic = Data(data.prefix(65)), rest = Data(data.dropFirst(65))
        guard let theirs = try? P256.KeyAgreement.PublicKey(x963Representation: oncePublic),
              let box = try? AES.GCM.SealedBox(combined: rest) else { return nil }
        for key in keys.values {
            guard let shared = try? key.sharedSecretFromKeyAgreement(with: theirs) else { continue }
            let labels: [(Data, Origin)] = [(info, .assistant), (mailInfo, .mail)]
            for (label, origin) in labels {
                let secret = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: oncePublic, sharedInfo: label, outputByteCount: 32)
                if let plain = try? AES.GCM.open(box, using: secret) { return (String(decoding: plain, as: UTF8.self), origin) }
            }
        }
        return nil
    }

    /// Locks a way in that a mail brought, the way the server locks an assistant's note, with a key of this device:
    /// it waits on the stay as a proposal. nil when the keychain is not available right now.
    static func sealFromMail(_ text: String) -> String? {
        guard let name = keys.keys.sorted().first ?? make(), let raw = Data(base64Encoded: name),
              let mine = try? P256.KeyAgreement.PublicKey(x963Representation: raw) else { return nil }
        let once = P256.KeyAgreement.PrivateKey()
        let oncePublic = once.publicKey.x963Representation
        guard let shared = try? once.sharedSecretFromKeyAgreement(with: mine) else { return nil }
        let secret = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: oncePublic, sharedInfo: mailInfo, outputByteCount: 32)
        guard let box = try? AES.GCM.seal(Data(text.utf8), using: secret), let locked = box.combined else { return nil }
        return (oncePublic + locked).base64EncodedString()
    }

    // A way in from a mail that the owner already decided about for this stay (entered or discarded) is not offered
    // again when the mail is read once more or a second mail repeats it. Only a fingerprint is kept.
    // The fingerprint is made with a secret from the keychain: the list lies in the preferences, which are part of a
    // backup, and a short door code must not be guessable from it. One per key this device holds, the first is kept.
    private static func mailMarks(_ text: String, _ stay: UUID) -> [String] {
        let message = Data(("mail|" + stay.uuidString + "|" + text).utf8)
        let label = Data("awaymate decided v1".utf8)
        return keys.sorted { $0.key < $1.key }.map { entry -> String in
            let secret = SymmetricKey(data: Data(SHA256.hash(data: entry.value.rawRepresentation + label)))
            let code = Data(HMAC<SHA256>.authenticationCode(for: message, using: secret))
            return code.prefix(8).map { String(format: "%02x", $0) }.joined()
        }
    }
    static func wasDecided(mailText: String, for stay: UUID) -> Bool {
        let known = list("accessHandled")
        return mailMarks(mailText, stay).contains { known.contains($0) }
    }
    static func decided(mailText: String, for stay: UUID) {
        // without a key (the keychain is not available right now) nothing is remembered: the text may be offered once more
        guard let first = mailMarks(mailText, stay).first else { return }
        UserDefaults.standard.set(Array((list("accessHandled") + [first]).suffix(200)), forKey: "accessHandled")
    }

    // Notes this device locked itself (from a mail) and has not yet seen arrive on the server. Until then the sync
    // stands up for them: a newer copy of the stay from the server carries no note and would drop them otherwise.
    static func isUnsent(_ sealed: String) -> Bool { list("accessUnsent").contains(mark(sealed)) }
    static func unsent(_ sealed: String) {
        UserDefaults.standard.set(Array((list("accessUnsent") + [mark(sealed)]).suffix(50)), forKey: "accessUnsent")
    }
    /// The server holds these notes now.
    static func sent(_ sealed: [String]) {
        let before = list("accessUnsent")
        guard !before.isEmpty else { return }
        let arrived = Set(sealed.map { mark($0) })
        let left = before.filter { !arrived.contains($0) }
        if left.count != before.count { UserDefaults.standard.set(left, forKey: "accessUnsent") }
    }

    /// A mail's note that brings nothing new to this device: the stay holds the same text here, or the owner decided
    /// about it here.
    static func isKnown(_ text: String, from origin: Origin, stored: String, stay: UUID) -> Bool {
        origin == .mail && (text == stored || wasDecided(mailText: text, for: stay))
    }

    /// The notification that a note waits on a stay, by where it came from. It never names the note itself.
    static func notice(_ origin: Origin, stay name: String) -> String {
        origin == .mail
            ? String(localized: "In einer Mail zu \(name) steht ein Zugangshinweis. Öffne die Unterkunft, um ihn anzusehen und einzutragen.")
            : String(localized: "Ein Assistent hat bei \(name) einen Zugangshinweis hinterlegt. Öffne die Unterkunft, um ihn anzusehen und zu übernehmen.")
    }
}
