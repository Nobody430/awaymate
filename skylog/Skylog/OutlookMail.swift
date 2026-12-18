import Foundation
import AuthenticationServices
import CryptoKit
import Security
import UIKit

enum MailError: LocalizedError {
    case noClientID, cancelled, auth(String), http(Int)

    var errorDescription: String? {
        switch self {
        case .noClientID: String(localized: "Keine Outlook-Client-ID hinterlegt (Einstellungen).")
        case .cancelled: String(localized: "Anmeldung abgebrochen.")
        case .auth(let msg): String(localized: "Anmeldung fehlgeschlagen: \(msg)")
        case .http(let code) where (500...599).contains(code): String(localized: "Outlook antwortet gerade nicht (Fehler \(code)). Die App versucht es später wieder.")
        case .http(let code): String(localized: "Outlook-Fehler (\(code)). Evtl. neu verbinden.")
        }
    }
}

enum Keychain {
    private static let service = "com.nobody430.skylog"

    private static func base(_ key: String, _ namespace: String?) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: namespace ?? service,
         kSecAttrAccount as String: key]
    }

    /// Only add when the item is known to be missing. An inaccessible existing item must survive an update.
    static func change(_ value: String?, update: () -> OSStatus, add: () -> OSStatus, delete: () -> OSStatus) -> Bool {
        guard value != nil else {
            let status = delete()
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let status = update()
        return status == errSecItemNotFound ? add() == errSecSuccess : status == errSecSuccess
    }

    @discardableResult
    static func set(_ value: String?, for key: String, namespace: String? = nil) -> Bool {
        let query = base(key, namespace)
        let attributes: [String: Any] = [kSecValueData as String: Data((value ?? "").utf8),
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        let changed = change(value, update: {
            SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }, add: {
            let item = query.merging(attributes) { _, new in new }
            return SecItemAdd(item as CFDictionary, nil)
        }, delete: {
            SecItemDelete(query as CFDictionary)
        })
        let (stored, sure) = read(key, namespace: namespace)
        guard changed, sure, stored == value else {
            PersistenceFailure.report(PersistenceFailure.keychainMessage)
            return false
        }
        return true
    }

    static func read(_ key: String, namespace: String? = nil) -> (String?, Bool) {
        var query = base(key, namespace)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        guard status == errSecSuccess, let data = out as? Data, let value = String(data: data, encoding: .utf8)
        else { return (nil, status == errSecItemNotFound) }
        return (value, true)
    }

    static func get(_ key: String) -> String? { read(key).0 }
}

/// Microsoft account login (Outlook.com / Hotmail / MSN / Microsoft 365) via OAuth 2.0 + PKCE.
final class OutlookAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = OutlookAuth()
    static let callbackScheme = "msauth.com.nobody430.skylog"
    static let redirectURI = "msauth.com.nobody430.skylog://auth"
    /// "consumers" works for personal Outlook/Hotmail/MSN accounts with both personal-only and mixed app registrations.
    private static let authority = "https://login.microsoftonline.com/consumers/oauth2/v2.0"
    private static let scope = "offline_access User.Read Mail.Read"
    private static let refreshKey = "outlookRefreshToken"

    private var accessToken: String?
    private var expiry: Date = .distantPast
    private var session: ASWebAuthenticationSession?

    /// The publisher's app registration at Microsoft (a public identifier, not a secret): with it "sign in with
    /// Outlook" works for everyone without registering anything. Whoever builds the app themselves under another
    /// bundle id enters their own in the settings.
    static let builtInClientID = "ffcfeb33-d694-44e0-a1cc-61bc7f9bcc06"

    var clientID: String {
        let own = (UserDefaults.standard.string(forKey: "outlookClientID") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return own.isEmpty ? Self.builtInClientID : own
    }
    var isConnected: Bool { Keychain.get(Self.refreshKey) != nil }

    @MainActor private var generation = 0

    @MainActor @discardableResult
    func signOut() -> Bool {
        generation &+= 1
        accessToken = nil
        expiry = .distantPast
        guard Keychain.set(nil, for: Self.refreshKey) else { return false }
        if !IMAPAccount.isConnected { MailBox.resetProgress() }
        return true
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    @MainActor
    func signIn() async throws {
        guard !clientID.isEmpty else { throw MailError.noClientID }
        let id = clientID
        let state = Self.randomString()
        let verifier = Self.randomString()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL

        var comps = URLComponents(string: Self.authority + "/authorize")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: id),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "response_mode", value: "query"),
            URLQueryItem(name: "scope", value: Self.scope),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]

        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: comps.url!, callbackURLScheme: Self.callbackScheme) { url, error in
                if let url { cont.resume(returning: url) } else { cont.resume(throwing: MailError.cancelled) }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() { cont.resume(throwing: MailError.cancelled) }
        }

        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard clientID == id, callback.scheme == Self.callbackScheme, callback.host == "auth",
              callback.path.isEmpty, items.first(where: { $0.name == "state" })?.value == state
        else { throw MailError.cancelled }
        if let err = items.first(where: { $0.name == "error_description" })?.value ?? items.first(where: { $0.name == "error" })?.value {
            throw MailError.auth(err.replacingOccurrences(of: "+", with: " "))
        }
        guard let code = items.first(where: { $0.name == "code" })?.value else { throw MailError.auth(String(localized: "kein Code")) }
        try await token([
            "client_id": id,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Self.redirectURI,
            "code_verifier": verifier,
            "scope": Self.scope,
        ])
    }

    @MainActor
    func validToken() async throws -> String {
        if let accessToken, expiry > Date().addingTimeInterval(60) { return accessToken }
        guard let refresh = Keychain.get(Self.refreshKey) else { throw MailError.auth(String(localized: "nicht verbunden")) }
        try await token([
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refresh,
            "scope": Self.scope,
        ])
        guard let accessToken else { throw MailError.auth(String(localized: "kein Token")) }
        return accessToken
    }

    private struct TokenResponse: Decodable {
        let access_token: String?
        let refresh_token: String?
        let expires_in: Double?
        let error_description: String?
        let error: String?
    }

    @MainActor
    private func token(_ form: [String: String]) async throws {
        let started = generation
        var request = URLRequest(url: URL(string: Self.authority + "/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = form.map { k, v in
            "\(k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)"
        }.joined(separator: "&").data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
        // A pending refresh must never restore credentials after sign-out or replace a newer account.
        guard generation == started, clientID == form["client_id"] else { throw MailError.cancelled }
        let response = try JSONDecoder().decode(TokenResponse.self, from: data)
        guard let access = response.access_token else {
            // Only a really invalid login signs out – not a temporary server problem
            if form["grant_type"] == "refresh_token", ["invalid_grant", "interaction_required"].contains(response.error ?? "") { signOut() }
            throw MailError.auth(response.error_description ?? String(localized: "unbekannt"))
        }
        if let refresh = response.refresh_token, !refresh.isEmpty {
            guard Keychain.set(refresh, for: Self.refreshKey) else { throw MailError.auth(PersistenceFailure.keychainMessage) }
        } else if form["grant_type"] == "authorization_code" {
            throw MailError.auth(String(localized: "kein Token"))
        }
        generation &+= 1
        if form["grant_type"] == "authorization_code", !IMAPAccount.isConnected { MailBox.resetProgress() }
        accessToken = access
        expiry = Date().addingTimeInterval(response.expires_in ?? 3600)
    }

    private static func randomString() -> String {
        Data((0..<48).map { _ in UInt8.random(in: .min ... .max) }).base64URL
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Searches the mailbox via Microsoft Graph for flight-related mails.
enum OutlookMail {
    static let queries = ["flight", "flug", "boarding", "boarding pass", "bordkarte", "booking confirmation",
                          "buchungsbestätigung", "buchungsbestaetigung", "itinerary", "reiseplan", "e-ticket", "eticket",
                          "check-in", "online check-in", "reservation", "reservierung", "booking.com", "flugbuchung",
                          "flight booking", "deine reise", "your trip", "ihre reise", "votre vol", "su vuelo",
                          "swiss", "lufthansa", "easyjet", "edelweiss", "ryanair", "eurowings", "iberia", "aerolineas",
                          "delta", "emirates", "qatar", "turkish", "klm", "air france", "british airways", "tap",
                          "skyscanner", "edreams", "opodo", "expedia", "lastminute", "kiwi.com",
                          "réservation", "reserva", "prenotazione", "carte d'embarquement", "tarjeta de embarque",
                          "carta d'imbarco", "cartão de embarque", "il tuo volo", "seu voo",
                          "united", "american airlines", "latam", "avianca", "aeromexico", "vueling", "ita airways", "air europa"]

    static func nextPage(_ link: String?) throws -> URL? {
        guard let link else { return nil }
        guard let url = URL(string: link), url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "graph.microsoft.com", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { throw MailError.http(0) }
        return url
    }

    private struct Page: Decodable {
        let value: [Message]
        let nextLink: String?
        enum CodingKeys: String, CodingKey {
            case value
            case nextLink = "@odata.nextLink"
        }
    }

    private struct Message: Decodable {
        let id: String
        let subject: String?
        let receivedDateTime: String?
        let body: Body?
        let from: From?
        let parentFolderId: String?
        let isDraft: Bool?
        struct Body: Decodable { let content: String? }
        struct From: Decodable {
            let emailAddress: Address?
            struct Address: Decodable { let name: String?; let address: String? }
        }
    }

    struct MailItem: Hashable {
        let id: String
        let subject: String
        let from: String
        let received: Date
        let text: String
    }

    /// The folders with what the mailbox's owner wrote: sent mails and drafts. A mail asking to rebook a flight
    /// is a wish, not a booking – read as one, it cancelled the flight and added the wished-for one.
    /// Also left out: what the mail provider itself sorted out as junk – and, for the automatic check (`watching`),
    /// what the owner threw away. If one of the folders cannot be looked up, the whole check is given up for this
    /// time (the next one tries again): reading the owner's own request as a booking is worse than reading late.
    private static func ownFolders(_ token: String, watching: Bool) async throws -> Set<String> {
        struct Folder: Decodable { let id: String }
        var ids: Set<String> = []
        for name in ["sentitems", "drafts", "outbox", "junkemail"] + (watching ? ["deleteditems"] : []) {
            guard let url = URL(string: "https://graph.microsoft.com/v1.0/me/mailFolders/\(name)?$select=id") else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            // a mailbox without that folder: nothing to leave out
            if code == 404 { continue }
            guard code == 200, let folder = try? JSONDecoder().decode(Folder.self, from: data) else { throw MailError.http(code == 200 ? 0 : code) }
            ids.insert(folder.id)
        }
        return ids
    }

    private static func isOwn(_ msg: Message, _ own: Set<String>) -> Bool {
        msg.isDraft == true || msg.parentFolderId.map(own.contains) == true
    }

    /// Mails received since a date, with `before`: and earlier than that (for the periodic background check).
    /// `cut`: there were more than could be read in one go; mails older than this time are still unread.
    static func recentMails(since: Date, before: Date? = nil) async throws -> (mails: [MailItem], cut: Date?) {
        let token = try await OutlookAuth.shared.validToken()
        let own = try await ownFolders(token, watching: true)
        let iso = ISO8601DateFormatter()
        var comps = URLComponents(string: "https://graph.microsoft.com/v1.0/me/messages")!
        var filter = "receivedDateTime ge \(iso.string(from: since))"
        if let before { filter += " and receivedDateTime lt \(iso.string(from: before))" }
        comps.queryItems = [
            URLQueryItem(name: "$filter", value: filter),
            URLQueryItem(name: "$orderby", value: "receivedDateTime desc"),
            URLQueryItem(name: "$select", value: "subject,receivedDateTime,body,from,parentFolderId,isDraft"),
            // small pages: Outlook answers 502/504 when a page with full mail texts gets too large
            URLQueryItem(name: "$top", value: "15"),
        ]
        var next: URL? = comps.url
        var mails: [MailItem] = []
        var pages = 0
        var oldest: Date?
        while let url = next, pages < 20 {
            var request = URLRequest(url: url)
            request.timeoutInterval = 45
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("outlook.body-content-type=\"text\"", forHTTPHeaderField: "Prefer")
            var (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
            if let code = (response as? HTTPURLResponse)?.statusCode, (500...599).contains(code) {
                // gateway hiccup: one more try after a short pause
                try await Task.sleep(for: .seconds(3))
                (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
            }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MailError.http((response as? HTTPURLResponse)?.statusCode ?? 0) }
            let page = try JSONDecoder().decode(Page.self, from: data)
            for msg in page.value {
                if let when = msg.receivedDateTime.flatMap({ iso.date(from: $0) }) { oldest = min(oldest ?? when, when) }
            }
            for msg in page.value where !isOwn(msg, own) {
                mails.append(MailItem(
                    id: msg.id, subject: msg.subject ?? "",
                    from: msg.from?.emailAddress?.address ?? msg.from?.emailAddress?.name ?? "",
                    received: msg.receivedDateTime.flatMap { iso.date(from: $0) } ?? Date(),
                    text: DocumentText.stripHTML(msg.body?.content ?? "")))
            }
            next = try nextPage(page.nextLink)
            pages += 1
        }
        // more than 20 pages: the older ones are read in a later round, from where this one stopped
        var cut: Date?
        if next != nil {
            DiagLog.add("mail", "Sehr viele neue Mails: die neuesten \(mails.count) wurden gelesen, die älteren folgen in der nächsten Runde")
            cut = oldest
        }
        return (mails, cut)
    }

    /// Fetches all mails matching the travel queries (deduplicated), newest first.
    static func fetchMails(progress: @escaping @MainActor (String) -> Void) async throws -> [MailItem] {
        let token = try await OutlookAuth.shared.validToken()
        var seen = Set<String>()
        var mails: [MailItem] = []
        let iso = ISO8601DateFormatter()
        let own = try await ownFolders(token, watching: false)
        for query in queries {
            await progress(String(localized: "Suche „\(query)“ … (\(seen.count) Mails)"))
            var comps = URLComponents(string: "https://graph.microsoft.com/v1.0/me/messages")!
            comps.queryItems = [
                URLQueryItem(name: "$search", value: "\"\(query)\""),
                URLQueryItem(name: "$select", value: "subject,receivedDateTime,body,from,parentFolderId,isDraft"),
                URLQueryItem(name: "$top", value: "50"),
            ]
            var next: URL? = comps.url
            var pages = 0
            while let url = next, pages < 30 {
                var request = URLRequest(url: url)
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.setValue("outlook.body-content-type=\"text\"", forHTTPHeaderField: "Prefer")
                let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard code == 200 else { throw MailError.http(code) }
                let page = try JSONDecoder().decode(Page.self, from: data)
                for msg in page.value where !seen.contains(msg.id) && !isOwn(msg, own) {
                    seen.insert(msg.id)
                    mails.append(MailItem(
                        id: msg.id, subject: msg.subject ?? "",
                        from: msg.from?.emailAddress?.address ?? msg.from?.emailAddress?.name ?? "",
                        received: msg.receivedDateTime.flatMap { iso.date(from: $0) } ?? Date(),
                        text: DocumentText.stripHTML(msg.body?.content ?? "")))
                }
                next = try nextPage(page.nextLink)
                pages += 1
            }
        }
        return mails.sorted { $0.received > $1.received }
    }

    static func scan(progress: @escaping @MainActor (String) -> Void) async throws -> [FlightCandidate] {
        let token = try await OutlookAuth.shared.validToken()
        var seen = Set<String>()
        var result: [String: FlightCandidate] = [:]
        let iso = ISO8601DateFormatter()
        // here too: not what the owner wrote, and not what the provider sorted out as junk
        let own = try await ownFolders(token, watching: false)

        for query in queries {
            await progress(String(localized: "Suche „\(query)“ … (\(seen.count) Mails geprüft)"))
            var comps = URLComponents(string: "https://graph.microsoft.com/v1.0/me/messages")!
            comps.queryItems = [
                URLQueryItem(name: "$search", value: "\"\(query)\""),
                URLQueryItem(name: "$select", value: "subject,receivedDateTime,body,parentFolderId,isDraft"),
                URLQueryItem(name: "$top", value: "50"),
            ]
            var next: URL? = comps.url
            var pages = 0
            while let url = next, pages < 30 {
                var request = URLRequest(url: url)
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.setValue("outlook.body-content-type=\"text\"", forHTTPHeaderField: "Prefer")
                let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard code == 200 else { throw MailError.http(code) }
                let page = try JSONDecoder().decode(Page.self, from: data)
                for msg in page.value where !seen.contains(msg.id) && !isOwn(msg, own) {
                    seen.insert(msg.id)
                    let text = (msg.subject ?? "") + "\n" + DocumentText.stripHTML(msg.body?.content ?? "")
                    let ref = msg.receivedDateTime.flatMap { iso.date(from: $0) } ?? Date()
                    for c in FlightTextParser.parse(text, source: msg.subject ?? String(localized: "E-Mail"), reference: ref)
                    where result[c.id] == nil {
                        result[c.id] = c
                    }
                }
                next = try nextPage(page.nextLink)
                pages += 1
            }
        }
        await progress(String(localized: "\(seen.count) Mails geprüft, \(result.count) Flüge gefunden."))
        return result.values.sorted { $0.date > $1.date }
    }
}
