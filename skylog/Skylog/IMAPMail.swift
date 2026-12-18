import Foundation
import Network

/// A mailbox reached over IMAP (Gmail, iCloud, GMX, Bluewin, Yahoo …): address, password and server.
/// The password is kept in the keychain and only ever sent to the mail provider.
enum IMAPAccount {
    private static var d: UserDefaults { .standard }

    static var user: String { d.string(forKey: "imapUser") ?? "" }
    static var host: String { d.string(forKey: "imapHost") ?? "" }
    static var port: Int { d.integer(forKey: "imapPort") == 0 ? 993 : d.integer(forKey: "imapPort") }
    static var password: String { Keychain.get("imapPassword") ?? "" }
    static var isConnected: Bool { !user.isEmpty && !host.isEmpty && !password.isEmpty }

    @MainActor
    static func save(user: String, password: String, host: String, port: Int) -> Bool {
        guard Keychain.set(password, for: "imapPassword") else { return false }
        d.set(user, forKey: "imapUser")
        d.set(host, forKey: "imapHost")
        d.set(port, forKey: "imapPort")
        MailBox.resetProgress()
        return true
    }

    @MainActor
    static func disconnect() -> Bool {
        guard Keychain.set(nil, for: "imapPassword") else { return false }
        for k in ["imapUser", "imapHost", "imapPort"] { d.removeObject(forKey: k) }
        MailBox.resetProgress()
        return true
    }

    enum Kind { case plain, appPassword, enableFirst, microsoft }

    /// Server and what the provider asks for, from the part of the address after the @.
    static func provider(for address: String) -> (host: String, kind: Kind)? {
        guard let domain = address.split(separator: "@").last?.lowercased() else { return nil }
        switch domain {
        case "gmail.com", "googlemail.com": return ("imap.gmail.com", .appPassword)
        case "icloud.com", "me.com", "mac.com": return ("imap.mail.me.com", .appPassword)
        case "yahoo.com", "yahoo.de", "yahoo.fr", "yahoo.it", "yahoo.es", "ymail.com": return ("imap.mail.yahoo.com", .appPassword)
        case "gmx.ch", "gmx.net", "gmx.de", "gmx.at": return ("imap.gmx.net", .enableFirst)
        case "web.de": return ("imap.web.de", .enableFirst)
        case "bluewin.ch", "bluemail.ch": return ("imaps.bluewin.ch", .plain)
        case "outlook.com", "outlook.de", "hotmail.com", "hotmail.ch", "hotmail.de", "live.com", "live.de", "msn.com": return ("", .microsoft)
        default: return nil
        }
    }
}

struct IMAPError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    static let closed = IMAPError(message: String(localized: "Die Verbindung zum Mailserver wurde beendet."))
    static let timeout = IMAPError(message: String(localized: "Der Mailserver antwortet nicht."))
}

/// A minimal IMAP client: enough to log in, look for recent mails and download them without marking them read.
final class IMAPSession: @unchecked Sendable {
    struct Reply {
        var text = ""
        var literals: [Data] = []
    }

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "awaymate.imap")
    private var buffer = Data()
    private var tag = 0

    init(host: String, port: Int) {
        connection = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: UInt16(clamping: port)) ?? 993, using: .tls)
    }

    /// Connects and reads the server's greeting.
    func open() async throws {
        let once = Once()
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: if once.first() { c.resume() }
                case .failed(let e), .waiting(let e): if once.first() { c.resume(throwing: e) }
                case .cancelled: if once.first() { c.resume(throwing: IMAPError.closed) }
                default: break
                }
            }
            connection.start(queue: queue)
        }
        connection.stateUpdateHandler = nil
        _ = try await line()
    }

    func close() { connection.cancel() }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func first() -> Bool {
            lock.lock(); defer { lock.unlock() }
            if done { return false }
            done = true
            return true
        }
    }

    private func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { c.resume(throwing: error) } else { c.resume() }
            })
        }
    }

    private func more() async throws {
        let data: Data = try await withCheckedThrowingContinuation { c in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, error in
                if let error { c.resume(throwing: error) }
                else if let data, !data.isEmpty { c.resume(returning: data) }
                else { c.resume(throwing: IMAPError.closed) }
            }
        }
        buffer.append(data)
    }

    /// One line without its line break.
    private func line() async throws -> Data {
        let crlf = Data([13, 10])
        while true {
            if let r = buffer.range(of: crlf) {
                let out = buffer.subdata(in: buffer.startIndex..<r.lowerBound)
                buffer = buffer.subdata(in: r.upperBound..<buffer.endIndex)
                return out
            }
            guard buffer.count < 4_000_000 else { throw IMAPError.closed }
            try await more()
        }
    }

    private func bytes(_ count: Int) async throws -> Data {
        while buffer.count < count { try await more() }
        let out = buffer.subdata(in: buffer.startIndex..<buffer.startIndex + count)
        buffer = buffer.subdata(in: buffer.startIndex + count..<buffer.endIndex)
        return out
    }

    /// "{123}" at the end of a line announces 123 raw bytes that follow.
    private static func literalSize(_ line: String) -> Int? {
        guard line.hasSuffix("}"), let open = line.lastIndex(of: "{") else { return nil }
        return Int(line[line.index(after: open)..<line.index(before: line.endIndex)])
    }

    /// Sends a command and collects the answers until the server says it is done.
    @discardableResult
    func command(_ text: String) async throws -> [Reply] {
        guard !text.utf8.contains(where: { $0 == 0 || $0 == 10 || $0 == 13 }) else { throw IMAPError.closed }
        try Task.checkCancellation()
        tag += 1
        let t = "a\(tag)"
        try await send(Data("\(t) \(text)\r\n".utf8))
        var replies: [Reply] = []
        while true {
            var reply = Reply()
            while true {
                let l = String(decoding: try await line(), as: UTF8.self)
                reply.text += l
                guard let n = Self.literalSize(l) else { break }
                guard n >= 0, n < 3_000_000 else { throw IMAPError.closed }
                reply.literals.append(try await bytes(n))
            }
            if reply.text.hasPrefix(t + " ") {
                let rest = reply.text.dropFirst(t.count + 1)
                guard rest.uppercased().hasPrefix("OK") else {
                    if text.hasPrefix("LOGIN ") { throw IMAPError(message: String(localized: "Anmeldung fehlgeschlagen.")) }
                    throw IMAPError(message: String(localized: "Der Mailserver hat abgelehnt: \(String(rest.prefix(160)))"))
                }
                return replies
            }
            replies.append(reply)
        }
    }

    static func quoted(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

/// Reads the text of a mail out of its raw form (headers, parts, encodings).
enum MIME {
    struct Message {
        var subject = ""
        var from = ""
        var id: String?
        var text = ""
    }

    private static func latin1(_ d: Data) -> String { String(data: d, encoding: .isoLatin1) ?? "" }

    /// Headers (names in lower case, folded lines joined) and the rest.
    private static func split(_ raw: String) -> (headers: [String: String], body: String) {
        let text = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let parts = text.range(of: "\n\n").map { (String(text[..<$0.lowerBound]), String(text[$0.upperBound...])) } ?? (text, "")
        var headers: [String: String] = [:]
        var name = ""
        for l in parts.0.split(separator: "\n", omittingEmptySubsequences: true) {
            if let first = l.first, first == " " || first == "\t" {
                if !name.isEmpty { headers[name, default: ""] += " " + l.trimmingCharacters(in: .whitespaces) }
            } else if let colon = l.firstIndex(of: ":") {
                name = l[..<colon].lowercased()
                // the first header of a kind counts (a mail has one subject)
                if headers[name] == nil { headers[name] = l[l.index(after: colon)...].trimmingCharacters(in: .whitespaces) }
            }
        }
        return (headers, parts.1)
    }

    /// `boundary="abc"` → abc
    private static func parameter(_ name: String, in header: String) -> String? {
        guard let r = header.range(of: name + "=", options: .caseInsensitive) else { return nil }
        var value = header[r.upperBound...]
        if value.hasPrefix("\"") {
            value = value.dropFirst()
            return value.firstIndex(of: "\"").map { String(value[..<$0]) }
        }
        return String(value.prefix { $0 != ";" && $0 != " " && $0 != "\t" })
    }

    private static func encoding(_ charset: String?) -> String.Encoding {
        guard let charset, !charset.isEmpty else { return .utf8 }
        let cf = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
        guard cf != kCFStringEncodingInvalidId else { return .utf8 }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }

    private static func string(_ data: Data, _ charset: String?) -> String {
        String(data: data, encoding: encoding(charset)) ?? String(data: data, encoding: .utf8) ?? latin1(data)
    }

    private static func quotedPrintable(_ s: String, header: Bool = false) -> Data {
        var out = Data()
        let bytes = Array((header ? s.replacingOccurrences(of: "_", with: " ") : s).utf8)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 61 /* = */ {
                if i + 1 < bytes.count, bytes[i + 1] == 10 { i += 2; continue }           // soft line break
                if i + 2 < bytes.count, let v = UInt8(String(decoding: bytes[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
                    out.append(v)
                    i += 3
                    continue
                }
            }
            out.append(bytes[i])
            i += 1
        }
        return out
    }

    /// "=?utf-8?B?…?=" and "=?iso-8859-1?Q?…?=" in subjects and sender names.
    static func decodeWords(_ s: String) -> String {
        guard s.contains("=?"), let regex = try? NSRegularExpression(pattern: "=\\?([^?]+)\\?([bBqQ])\\?([^?]*)\\?=") else { return s }
        // encoded words that follow each other belong together, the space between them does not count
        let joined = s.replacingOccurrences(of: "\\?=\\s+=\\?", with: "?==?", options: .regularExpression)
        var out = ""
        var last = joined.startIndex
        for m in regex.matches(in: joined, range: NSRange(joined.startIndex..., in: joined)) {
            guard let whole = Range(m.range, in: joined), let cs = Range(m.range(at: 1), in: joined),
                  let kind = Range(m.range(at: 2), in: joined), let payload = Range(m.range(at: 3), in: joined) else { continue }
            out += joined[last..<whole.lowerBound]
            let data = joined[kind].lowercased() == "b" ? (Data(base64Encoded: String(joined[payload]), options: .ignoreUnknownCharacters) ?? Data())
                : quotedPrintable(String(joined[payload]), header: true)
            out += string(data, String(joined[cs]))
            last = whole.upperBound
        }
        return out + joined[last...]
    }

    /// The readable text of one part: plain text if there is some, otherwise the HTML without its tags.
    private static func text(headers: [String: String], body: String, depth: Int = 0) -> (plain: String, html: String) {
        let type = (headers["content-type"] ?? "text/plain").lowercased()
        if type.hasPrefix("multipart/"), depth < 6, let boundary = parameter("boundary", in: headers["content-type"] ?? "") {
            var plain = "", html = ""
            for piece in body.components(separatedBy: "--" + boundary).dropFirst() {
                if piece.hasPrefix("--") { break }
                let part = split(piece.drop { $0 == "\n" }.description)
                let t = text(headers: part.headers, body: part.body, depth: depth + 1)
                plain += t.plain
                html += t.html
            }
            return (plain, html)
        }
        guard type.hasPrefix("text/") else { return ("", "") }
        let transfer = (headers["content-transfer-encoding"] ?? "").lowercased()
        let data: Data
        if transfer.contains("base64") {
            data = Data(base64Encoded: body, options: .ignoreUnknownCharacters) ?? Data()
        } else if transfer.contains("quoted-printable") {
            data = quotedPrintable(body)
        } else {
            data = body.data(using: .isoLatin1) ?? Data(body.utf8)
        }
        let decoded = string(data, parameter("charset", in: headers["content-type"] ?? ""))
        return type.hasPrefix("text/html") ? ("", decoded) : (decoded, "")
    }

    static func parse(_ raw: Data) -> Message {
        // bytes are kept one to one as Latin-1 characters until the text of a part is decoded with its own charset
        let (headers, body) = split(latin1(raw))
        let t = text(headers: headers, body: body)
        var m = Message()
        m.subject = decodeWords(headers["subject"] ?? "")
        m.from = decodeWords(headers["from"] ?? "")
        m.id = headers["message-id"]
        let plain = t.plain.trimmingCharacters(in: .whitespacesAndNewlines)
        m.text = plain.count > 80 ? plain : DocumentText.stripHTML(t.html) + (plain.isEmpty ? "" : "\n" + plain)
        return m
    }
}

/// The mails of the IMAP mailbox, in the shape the rest of the app works with.
enum IMAPMail {
    private static func timeout<T: Sendable>(_ seconds: Double, _ session: IMAPSession, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                session.close()
                throw IMAPError.timeout
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw IMAPError.timeout }
            return first
        }
    }

    private static let searchDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "d-MMM-yyyy"
        return f
    }()

    private static let internalDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d-MMM-yyyy HH:mm:ss Z"
        return f
    }()

    /// Logs in and counts the mails of the inbox – to check address, password and server.
    static func test(user: String, password: String, host: String, port: Int) async throws -> Int {
        let session = IMAPSession(host: host, port: port)
        defer { session.close() }
        return try await timeout(30, session) {
            try await session.open()
            try await session.command("LOGIN \(IMAPSession.quoted(user)) \(IMAPSession.quoted(password))")
            let replies = try await session.command("EXAMINE INBOX")
            _ = try? await session.command("LOGOUT")
            for r in replies {
                let words = r.text.split(separator: " ")
                if words.count >= 3, words[0] == "*", words[2].uppercased() == "EXISTS", let n = Int(words[1]) { return n }
            }
            return 0
        }
    }

    private static func capture(_ text: String, _ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    /// Mails received since a date (with `before`: and earlier than that), newest first, each cut off after 150 kB.
    /// A very full mailbox is read as far as 250 mails and about a minute reach; `cut` then says how far back the
    /// reading got, and the older mails are read in a later round. Nothing is marked as read.
    @MainActor
    static func recentMails(since: Date, before: Date? = nil) async throws -> (mails: [OutlookMail.MailItem], cut: Date?) {
        let user = IMAPAccount.user, password = IMAPAccount.password
        let session = IMAPSession(host: IMAPAccount.host, port: IMAPAccount.port)
        defer { session.close() }
        return try await timeout(120, session) {
            try await session.open()
            try await session.command("LOGIN \(IMAPSession.quoted(user)) \(IMAPSession.quoted(password))")
            try await session.command("EXAMINE INBOX")
            // SINCE and BEFORE know days only; a day earlier and two later, and the exact time is checked below
            var search = "UID SEARCH SINCE \(searchDate.string(from: since.addingTimeInterval(-86400)))"
            if let before { search += " BEFORE \(searchDate.string(from: before.addingTimeInterval(2 * 86400)))" }
            let found = try await session.command(search)
            var uids = found.filter { $0.text.uppercased().hasPrefix("* SEARCH") }
                .flatMap { $0.text.split(separator: " ").dropFirst(2).compactMap { Int($0) } }.sorted()
            let began = Date()
            // Many mails: ask for the arrival times alone first and keep only what really came after `since` (the
            // search above counts whole days, one too many). Before, simply the newest 60 were read and the older
            // ones of a busy mailbox were never looked at.
            if uids.count > 60 {
                var times: [Int: Date] = [:], recent: Set<Int> = []
                for start in stride(from: 0, to: uids.count, by: 200) {
                    let part = uids[start..<min(start + 200, uids.count)].map { String($0) }.joined(separator: ",")
                    guard let replies = try? await session.command("UID FETCH \(part) (INTERNALDATE)") else { break }
                    for r in replies {
                        guard let uid = capture(r.text, "UID (\\d+)").flatMap({ Int($0) }),
                              let stamp = capture(r.text, "INTERNALDATE \"([^\"]+)\""),
                              let when = internalDate.date(from: stamp.trimmingCharacters(in: .whitespaces)) else { continue }
                        times[uid] = when
                        if when >= since, before.map({ when < $0 }) ?? true { recent.insert(uid) }
                    }
                }
                // a mail whose time could not be read stays in: its time is checked again when it is fetched
                uids = uids.filter { times[$0] == nil || recent.contains($0) }
                // Read by arrival time, not by number: a mail moved into the inbox later has a high number and an
                // old time. Where the reading stops must be a time before which nothing was left out, or the round
                // that reads the older mails would miss some.
                uids.sort { a, b in
                    let first = times[a] ?? Date.distantFuture, second = times[b] ?? Date.distantFuture
                    return first == second ? a < b : first < second
                }
            }
            var mails: [OutlookMail.MailItem] = []
            var read = 0
            // how far back the reading got, and where it stopped when it did not get through
            var oldest: Date?
            var cut: Date?
            for uid in uids.reversed() {
                // The newest 60 are always read to the end: on a slow connection the whole check then fails and is
                // tried again later, instead of leaving the older half unread for good. Beyond them the reading
                // stops in time (counted from the start, the arrival times above included) or after 250 mails.
                if read >= 250 || (read >= 60 && Date().timeIntervalSince(began) > 70) {
                    DiagLog.add("mail", "Sehr viele neue Mails: \(uids.count - read) ältere folgen in der nächsten Runde")
                    cut = oldest
                    break
                }
                read += 1
                let replies = try await session.command("UID FETCH \(uid) (INTERNALDATE BODY.PEEK[]<0.150000>)")
                guard let reply = replies.first(where: { !$0.literals.isEmpty }), let raw = reply.literals.first else { continue }
                var received = Date()
                if let r = reply.text.range(of: "INTERNALDATE \""), let end = reply.text[r.upperBound...].firstIndex(of: "\""),
                   let d = internalDate.date(from: reply.text[r.upperBound..<end].trimmingCharacters(in: .whitespaces)) {
                    received = d
                    oldest = min(oldest ?? d, d)
                }
                guard received >= since, before.map({ received < $0 }) ?? true else { continue }
                let m = MIME.parse(raw)
                mails.append(OutlookMail.MailItem(id: "imap-" + (m.id ?? "\(user)-\(uid)"), subject: m.subject, from: m.from,
                                                  received: received, text: m.text))
            }
            _ = try? await session.command("LOGOUT")
            return (mails, cut)
        }
    }
}

/// The mailbox the app reads: IMAP when one is set up, otherwise Outlook.
@MainActor
enum MailBox {
    private(set) static var generation = 0

    static func resetProgress() {
        generation &+= 1
        for key in ["mailBacklog", "mailCancelled", "processedMailIDs", "lastMailCheck", "mailFailures",
                    "mailLastAttempt", "mailWatchError"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static var isConnected: Bool { IMAPAccount.isConnected || OutlookAuth.shared.isConnected }

    /// `cut`: the mailbox was too full to be read through; mails older than this time are still unread.
    static func recentMails(since: Date, before: Date? = nil) async throws -> (mails: [OutlookMail.MailItem], cut: Date?) {
        if IMAPAccount.isConnected { return try await IMAPMail.recentMails(since: since, before: before) }
        return try await OutlookMail.recentMails(since: since, before: before)
    }
}
