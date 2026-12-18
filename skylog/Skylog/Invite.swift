import Foundation

/// An invitation from someone who runs their own Awaymate server: flight search, live status and notifications
/// work through that server and its keys, with nothing to set up. The code is the guest's password there and
/// only opens the guest part of the server.
enum Invite {
    private static var d: UserDefaults { .standard }

    static var server: String { d.string(forKey: "inviteServer") ?? "" }
    static var code: String { Secrets.get("inviteCode") }
    static var host: String { d.string(forKey: "inviteName") ?? "" }

    /// In use: a code is stored and no server of one's own is set up (that one always comes first).
    static var active: Bool {
        !server.isEmpty && !code.isEmpty && Secrets.get("pushServerToken").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    /// What the inviting server can look up (depends on the keys its owner entered).
    static var hasAeroDataBox: Bool { active && d.bool(forKey: "inviteADB") }
    static var hasFlightAware: Bool { active && d.bool(forKey: "inviteFA") }

    /// Takes "awaymate://invite?s=server&c=code", "server#code" or "server code" apart.
    static func parse(_ text: String) -> (server: String, code: String)? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // the whole invitation message may be pasted: the link stands somewhere inside it
        if let found = t.range(of: "awaymate://invite\\?[^\\s<>\"]+", options: [.regularExpression, .caseInsensitive]) {
            t = String(t[found])
            while let last = t.last, ".,;:!?)".contains(last) { t.removeLast() }
        }
        var server = "", code = ""
        if let c = URLComponents(string: t), c.scheme?.lowercased() == "awaymate" {
            guard c.host?.lowercased() == "invite", c.path.isEmpty, c.user == nil, c.password == nil,
                  c.port == nil, let fields = c.queryItems, fields.count == 2 else { return nil }
            server = fields.first { $0.name == "s" }?.value ?? ""
            code = fields.first { $0.name == "c" }?.value ?? ""
        } else {
            let parts = t.split(whereSeparator: { $0 == "#" || $0 == " " || $0 == "\n" }).map(String.init)
            guard parts.count == 2 else { return nil }
            server = parts[0]
            code = parts[1]
        }
        if server.lowercased().hasPrefix("https://") { server.removeFirst(8) }
        while server.hasSuffix("/") { server.removeLast() }
        let parts = server.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 1 || (parts.count == 2 && (1...65535).contains(Int(parts[1]) ?? 0)),
              let host = parts.first, host.contains("."), host.count <= 253,
              host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ label in
                  (1...63).contains(label.count) && label.first != "-" && label.last != "-" &&
                  label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
              }),
              (12...32).contains(code.count), code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return (server, code)
    }

    struct Status {
        let name: String
        let limit: Int
        let used: Int
    }

    private static func url(_ path: String, server: String, query: [URLQueryItem] = []) -> URL? {
        var c = URLComponents(string: "https://" + server + path)
        if !query.isEmpty { c?.queryItems = query }
        return c?.url
    }

    /// Asks the server whether the code is valid. Throws with a text for the user when it is not.
    static func check(server: String, code: String) async throws -> (status: Status, fa: Bool, adb: Bool) {
        guard let url = url("/g/hello", server: server) else { throw APIError.notFound }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("Bearer \(code)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
        // the inviting server has moved: an accepted invitation follows it
        if active, server == Invite.server, await PushClient.followMove(data, response) {
            throw AIClient.Failure(message: String(localized: "Der Server der Einladung ist umgezogen. Bestätige die neue Adresse in der App."))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["ok"] as? Bool == true else {
            throw AIClient.Failure(message: status == 401 ? String(localized: "Dieser Einladungscode ist nicht (mehr) gültig.")
                                   : String(localized: "Der Server der Einladung antwortet nicht wie erwartet (Fehler \(status))."))
        }
        return (Status(name: json["name"] as? String ?? "", limit: json["limit"] as? Int ?? 0, used: json["used"] as? Int ?? 0),
                json["fa"] as? Bool ?? false, json["adb"] as? Bool ?? false)
    }

    /// Redeems an invitation. Returns nil when it worked, otherwise what went wrong.
    @MainActor
    static func accept(_ text: String) async -> String? {
        guard let (server, code) = parse(text) else {
            return String(localized: "Das ist kein Einladungscode. Füge die ganze Einladung ein, so wie du sie bekommen hast.")
        }
        do {
            let r = try await check(server: server, code: code)
            PushClient.bindLegacyRevocations()
            guard Secrets.set(code, for: "inviteCode") else { return PersistenceFailure.keychainMessage }
            d.set(server, forKey: "inviteServer")
            d.set(r.status.name, forKey: "inviteName")
            d.set(r.fa, forKey: "inviteFA")
            d.set(r.adb, forKey: "inviteADB")
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// How much of this month's allowance is used; also refreshes what the server can look up.
    static func status() async -> Status? {
        let address = server, ticket = code
        guard active, let r = try? await check(server: address, code: ticket),
              active, server == address, code == ticket else { return nil }
        d.set(r.fa, forKey: "inviteFA")
        d.set(r.adb, forKey: "inviteADB")
        return r.status
    }

    @MainActor
    static func leave() -> Bool {
        PushClient.bindLegacyRevocations()
        guard Secrets.set("", for: "inviteCode") else { return false }
        for k in ["inviteServer", "inviteName", "inviteFA", "inviteADB"] { d.removeObject(forKey: k) }
        return true
    }

    /// A request to one of the data services, sent to the inviting server instead ("adb" or "fa").
    static func request(_ service: String, path: String, query: [URLQueryItem]) -> URLRequest? {
        guard active, let url = url("/g/\(service)" + path, server: server, query: query) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        request.setValue("Bearer \(code)", forHTTPHeaderField: "Authorization")
        return request
    }
}
