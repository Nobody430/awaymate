import Foundation
import CryptoKit
import UIKit
import Observation

/// Requests with credentials or a private body must never follow an HTTP redirect.
/// A server move uses a 410 response and requires the user's confirmation.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    static let shared = NoRedirects()

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// A confirmation can clear only its own server's and role's pending links. Rotating the
/// owner's password does not change the server. Two guest invitations are distinct accounts.
struct RevocationQueue {
    private let defaults: UserDefaults
    let key: String

    init(server: String, guest: String?, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let identity = (guest.map { "guest|" + $0 } ?? "owner") + "|" + server
        key = "revokedShares." + Data(SHA256.hash(data: Data(identity.utf8))).base64EncodedString()
    }

    var pending: [String] { defaults.stringArray(forKey: key) ?? [] }

    func add(_ links: [String]) {
        guard !links.isEmpty else { return }
        let existing = pending
        defaults.set(existing + links.filter { !existing.contains($0) }, forKey: key)
    }

    func confirm(_ links: [String]) {
        let remaining = pending.filter { !links.contains($0) }
        if remaining.isEmpty { defaults.removeObject(forKey: key) }
        else { defaults.set(remaining, forKey: key) }
    }

    func adoptLegacy() {
        guard let old = defaults.stringArray(forKey: "revokedSharesPending") else { return }
        add(old)
        defaults.removeObject(forKey: "revokedSharesPending")
    }

    func move(to destination: RevocationQueue) {
        guard key != destination.key else { return }
        destination.add(pending)
        defaults.removeObject(forKey: key)
    }
}

/// Queue the remote revocation first, even if a full disk prevents local cleanup.
struct ShareRevocation {
    private(set) var count = 0
    private(set) var savedLocally = true

    mutating func end(_ token: String, queue: (String) -> Void, cleanup: () -> Bool) {
        queue(token)
        count += 1
        if !cleanup() { savedLocally = false }
    }
}

/// The server can accept a sync yet omit expired, revoked or over-limit pages.
struct ShareReceipt: Decodable {
    struct Page: Decodable { let token: String; let count: Int }
    let trips: [Page]
    let flights: [String]

    static func parse(status: Int, data: Data) -> ShareReceipt? {
        struct Response: Decodable { let ok: Bool; let published: ShareReceipt }
        guard status == 200, let response = try? JSONDecoder().decode(Response.self, from: data), response.ok else { return nil }
        return response.published
    }

    func includesTrip(_ token: String, count: Int) -> Bool {
        trips.contains { $0.token == token && $0.count == count }
    }
}

/// In-memory only. Switching servers or an unsuccessful sync requires fresh confirmation.
@Observable
final class ShareConfirmation {
    private var source = ""
    private var last: ShareReceipt?

    func receive(source: String, status: Int, data: Data) {
        self.source = source
        last = ShareReceipt.parse(status: status, data: data)
    }

    func receipt(for source: String) -> ShareReceipt? { self.source == source ? last : nil }
}

enum TripPublication {
    static let maxTrips = 5
    static let maxItems = 60

    static func selected(_ trips: [Trip]) -> [Trip] {
        Array(trips.lazy.filter { $0.shareToken != nil }.prefix(maxTrips))
    }

    static func hasRoom(for trip: Trip, in trips: [Trip]) -> Bool {
        let pages = selected(trips)
        return pages.count < maxTrips || pages.contains { $0.id == trip.id }
    }
}

/// Connection to the Awaymate push server: registers the device and syncs upcoming flights.
@MainActor
enum PushClient {
    private static var ownURL: String { (UserDefaults.standard.string(forKey: "pushServerURL") ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private static var ownToken: String { Secrets.get("pushServerToken").trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The user's own server – or, for a guest, the server of whoever invited them (with the invitation code as password).
    static var isGuest: Bool { Invite.active }
    static var serverURL: String { isGuest ? Invite.server : ownURL }
    static var serverToken: String { isGuest ? Invite.code : ownToken }
    static var isConfigured: Bool { !serverURL.isEmpty && !serverToken.isEmpty }
    /// Things only the owner of a server can use: sync between devices, the connector, invitations.
    static var isOwner: Bool { isConfigured && !isGuest }

    /// The server has moved: it answers its own phones and guests with the new address (410, {"moved": "https://…"}).
    /// Nothing is sent to the new address yet: the owner is asked first (the password and keys would go there).
    /// Returns true when a move was announced.
    @discardableResult
    static func followMove(_ data: Data, _ response: URLResponse?) -> Bool {
        guard (response as? HTTPURLResponse)?.statusCode == 410, let origin = response?.url,
              (isGuest ? ["/g/sync", "/g/hello"] : ["/sync", "/data"]).contains(where: { endpoint($0) == origin }),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let to = json["moved"] as? String, let url = URL(string: to), url.scheme == "https",
              let host = url.host, host.range(of: "^[a-z0-9.-]+$", options: .regularExpression) != nil else { return false }
        guard host != origin.host else { return false }
        if UserDefaults.standard.string(forKey: "pendingServerMove") != host {
            UserDefaults.standard.set(host, forKey: "pendingServerMove")
            DiagLog.add("server", "Server meldet eine neue Adresse – wartet auf Bestätigung")
        }
        UserDefaults.standard.set(moveSource, forKey: "pendingServerMoveFrom")
        NotificationCenter.default.post(name: .serverMoved, object: host)
        return true
    }

    /// Who announced the move that waits: the role and the address. A move only ever applies to the server that
    /// announced it – otherwise a new address named by an inviter's server could later be taken for the own server,
    /// and the own password and keys would be sent there.
    private static var moveSource: String { (isGuest ? "guest|" : "own|") + serverURL.lowercased() }

    /// Forgets an announced move that does not belong to the server in use any more (the invitation was left, or
    /// another server was entered meanwhile). Called at start and before a move is accepted.
    static func dropStaleMove() {
        bindLegacyRevocations()
        let d = UserDefaults.standard
        guard d.string(forKey: "pendingServerMove") != nil, d.string(forKey: "pendingServerMoveFrom") != moveSource else { return }
        d.removeObject(forKey: "pendingServerMove")
        d.removeObject(forKey: "pendingServerMoveFrom")
    }

    /// The owner said yes: from now on the app talks to the new address.
    static func acceptMove() {
        dropStaleMove()
        let d = UserDefaults.standard
        guard let host = d.string(forKey: "pendingServerMove") else { return }
        d.removeObject(forKey: "pendingServerMove")
        d.removeObject(forKey: "pendingServerMoveFrom")
        let previous = revocations
        d.set(host, forKey: isGuest ? "inviteServer" : "pushServerURL")
        // Only the explicit server-move confirmation transfers pending requests.
        previous.move(to: revocations)
        DiagLog.add("server", "Neue Server-Adresse übernommen")
        scheduleSync()
        Task { await DeviceSync.sync() }
    }

    /// Language the app is shown in ("de", "en" …) – the server writes its notifications in it.
    static var appLanguage: String { String((Bundle.main.preferredLocalizations.first ?? "de").prefix(2)) }

    static var deviceToken: String? {
        get { UserDefaults.standard.string(forKey: "apnsDeviceToken") }
        set { UserDefaults.standard.set(newValue, forKey: "apnsDeviceToken") }
    }

    private static var liveTokens: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "liveActivityTokens") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "liveActivityTokens") }
    }

    static var lastStatus: String?

    /// The phone's passes for the push relay, kept in the keychain: one for the phone and one per Live Activity,
    /// each for the push address it was made for. The relay sends them to this phone as silent pushes; the app hands
    /// them to its own server, which shows them with every notification for this phone.
    private struct RelayPasses: Codable { var token = ""; var pass: String?; var live: [String: String] = [:] }
    private static var passes: RelayPasses {
        get {
            let kept = (try? JSONDecoder().decode(RelayPasses.self, from: Data(Secrets.get("relayPass").utf8))) ?? RelayPasses()
            // a new push address makes the old passes worthless
            return kept.token == (deviceToken ?? "") ? kept : RelayPasses(token: deviceToken ?? "")
        }
        set { Secrets.set(String(data: (try? JSONEncoder().encode(newValue)) ?? Data(), encoding: .utf8) ?? "", for: "relayPass") }
    }
    private static func validPass(_ t: String) -> Bool { t.range(of: "^[A-Za-z0-9_-]{20,64}$", options: .regularExpression) != nil }

    /// How notifications reach this phone, as the server last said: "direct", "ready", "waiting" or nil (unknown)
    static var relayState: String? {
        get { UserDefaults.standard.string(forKey: "relayState") }
        set { UserDefaults.standard.set(newValue, forKey: "relayState") }
    }

    static func receivedRelayTicket(_ ticket: String) {
        guard validPass(ticket), deviceToken != nil else { return }
        var p = passes
        guard p.pass != ticket else { return }
        p.pass = ticket
        passes = p
        DiagLog.add("push", "Ausweis für das Push-Relay erhalten")
        scheduleSync()
    }

    static func receivedRelayLiveTicket(_ info: [String: Any]) {
        guard let token = info["token"] as? String, let ticket = info["ticket"] as? String, validPass(ticket),
              liveTokens.values.contains(token) else { return }
        var p = passes
        guard p.live[token] != ticket else { return }
        p.live[token] = ticket
        passes = p
        DiagLog.add("push", "Ausweis für eine Live-Aktivität erhalten")
        scheduleSync()
    }

    /// Links the owner took back: they go to the server with the next sync and are kept there for good, so a phone
    /// that missed the change cannot publish them again.
    private static var revocations: RevocationQueue {
        RevocationQueue(server: endpoint("/")?.absoluteString ?? serverURL, guest: isGuest ? serverToken : nil)
    }

    /// The old format had no origin. Associate it with the configured account before any edit.
    static func bindLegacyRevocations() {
        if isConfigured { revocations.adoptLegacy() }
    }

    /// Links were taken back, but the server has not been told yet (no connection, or it did not answer).
    static var revokesWaiting: Bool { !revocations.pending.isEmpty }

    static func revokeShare(_ token: String?) {
        guard let token, !token.isEmpty else { return }
        revocations.add([token])
        scheduleSync()
    }

    /// Revocations and local cleanup are independent. Report both outcomes to the caller.
    static func revokeAllShares() -> ShareRevocation {
        var result = ShareRevocation()
        for var trip in TripStore.shared.trips {
            guard let token = trip.shareToken else { continue }
            trip.shareToken = nil
            result.end(token, queue: { revokeShare($0) }) { TripStore.shared.upsert(trip) }
        }
        for var flight in FlightStore.shared.flights {
            guard let token = flight.shareToken else { continue }
            flight.shareToken = nil
            result.end(token, queue: { revokeShare($0) }) { FlightStore.shared.update(flight) }
        }
        scheduleSync()
        return result
    }

    static func register() {
        // an earlier build kept the relay pass in the ordinary settings; it lives in the keychain now
        UserDefaults.standard.removeObject(forKey: "relayTicket")
        UserDefaults.standard.removeObject(forKey: "relayTicketFor")
        UIApplication.shared.registerForRemoteNotifications()
    }

    static func didRegister(_ token: Data) {
        deviceToken = token.map { String(format: "%02x", $0) }.joined()
        scheduleSync()
    }

    static func setLiveToken(flightID: String, token: Data) {
        var t = liveTokens
        t[flightID] = token.map { String(format: "%02x", $0) }.joined()
        liveTokens = t
        scheduleSync()
    }

    private static var pending: Task<Void, Never>?

    /// Debounced sync after changes.
    static func scheduleSync() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            pending = nil
            await sync()
        }
    }

    static func endpoint(_ path: String) -> URL? {
        endpoint(path, server: serverURL)
    }

    static func endpoint(_ path: String, server: String) -> URL? {
        var base = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, !base.contains(where: { $0.isWhitespace }) else { return nil }
        if base.contains("://"), !base.lowercased().hasPrefix("http://"), !base.lowercased().hasPrefix("https://") { return nil }
        // always encrypted, also when someone typed http://
        if base.lowercased().hasPrefix("http://") { base = "https://" + base.dropFirst(7) }
        if !base.lowercased().hasPrefix("https://") { base = "https://" + base }
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + path), Safe.web(url), url.query == nil, url.fragment == nil else { return nil }
        return url
    }

    /// Flights whose cancellation this phone announced itself (see MailWatcher). Everything else the data source
    /// reports is announced by the server, also what the phone learnt first.
    private static var toldCancelled: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "pushToldCancelled") ?? []) }
        set { UserDefaults.standard.set(Array(Array(newValue).sorted().suffix(60)), forKey: "pushToldCancelled") }
    }

    static func noteToldCancelled(_ id: UUID) {
        let here = Set(FlightStore.shared.flights.map { $0.id.uuidString })
        var told = toldCancelled.filter { here.contains($0) }
        told.insert(id.uuidString)
        toldCancelled = told
    }

    /// The server said in its last answer that it handles flights reported as over (older servers would go on
    /// watching a landed flight's aircraft).
    private static var serverKnowsOver: Bool {
        get { UserDefaults.standard.bool(forKey: "pushServerKnowsOver") }
        set { UserDefaults.standard.set(newValue, forKey: "pushServerKnowsOver") }
    }

    private static func payload(for f: Flight) -> [String: Any]? {
        guard let dep = f.departure.best else { return nil }
        let iso = ISO8601DateFormatter()
        var p: [String: Any] = [
            "id": f.id.uuidString, "number": FlightStore.normalizedNumber(f.number),
            "from": f.departure.code, "to": f.arrival.code, "toCity": f.arrival.displayCity,
            "dep": iso.string(from: dep), "depTz": f.departure.tz.identifier, "arrTz": f.arrival.tz.identifier,
            "statusLabel": f.normalizedStatus.label, "longHaul": (f.computedDistanceKm ?? 0) > 3500,
        ]
        if let arr = f.arrival.best { p["arr"] = iso.string(from: arr) }
        // for the status page: cities and the originally planned times
        p["fromCity"] = f.departure.displayCity
        p["state"] = f.normalizedStatus.rawValue      // language-independent status for the status page
        // a cancellation this phone has told its owner itself (it came by mail): the server does not say it again
        if f.normalizedStatus == .canceled, toldCancelled.contains(f.id.uuidString) { p["told"] = true }
        if let s = f.departure.scheduled { p["depPlanned"] = iso.string(from: s) }
        if let s = f.arrival.scheduled { p["arrPlanned"] = iso.string(from: s) }
        if let cs = LiveADSB.callsign(for: f) { p["callsign"] = cs }
        if let g = f.departure.gate { p["gate"] = g }
        if let t = f.departure.terminal { p["terminal"] = t }
        if let c = f.departure.checkInDesk, !c.isEmpty { p["checkIn"] = c }
        if let c = f.arrival.coordinate { p["toLat"] = c.latitude; p["toLon"] = c.longitude }
        if let c = f.departure.coordinate { p["fromLat"] = c.latitude; p["fromLon"] = c.longitude }
        if let fa = f.faFlightID { p["faFlightID"] = fa }
        if let share = f.shareToken { p["share"] = share }
        if let hex = f.icao24, !hex.isEmpty { p["icao24"] = hex.lowercased() }
        if let reg = f.aircraftReg, !reg.isEmpty { p["reg"] = reg }
        // what the app itself sees right now – the status page shows the newer of this and the server's own data
        if let pos = f.liveTelemetry, f.isInAir {
            var q: [String: Any] = ["t": Safe.int(pos.timestamp.timeIntervalSince1970 * 1000), "ground": pos.onGround]
            if f.livePosition != nil { q["lat"] = pos.lat; q["lon"] = pos.lon }      // coordinates only when they are real
            if let a = pos.altitudeM { q["altFt"] = a / 0.3048 }
            if let v = pos.speedKmh { q["kt"] = v / 1.852 }
            if let h = pos.heading { q["track"] = h }
            if let r = pos.verticalRate { q["fpm"] = r * 196.85 }
            p["pos"] = q
        }
        return p
    }

    private static let shares = ShareConfirmation()
    private static var syncID = UUID()

    static func newShareToken() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        return String((0..<32).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
    }

    static func tripLink(_ token: String, count: Int) -> URL? {
        guard isConfigured, validPass(token), !revocations.pending.contains(token),
              shares.receipt(for: revocations.key)?.includesTrip(token, count: count) == true else { return nil }
        return endpoint("/t/" + token)
    }

    static func flightLink(_ token: String) -> URL? {
        guard isConfigured, validPass(token), !revocations.pending.contains(token),
              shares.receipt(for: revocations.key)?.flights.contains(token) == true else { return nil }
        return endpoint("/s/" + token)
    }

    /// Build the preview and upload from the same allowed fields and limits.
    static func tripItems(flights: [Flight], bookings: [TravelBooking]) -> (total: Int, items: [[String: Any]], omitted: [TripStep]) {
        let iso = ISO8601DateFormatter()
        let steps = TripStep.timeline(flights: flights, bookings: bookings.filter { !$0.cancelled })
        var omitted: [TripStep] = []
        var items: [[String: Any]] = []
        for step in steps {
            guard items.count < TripPublication.maxItems else { omitted.append(step); continue }
            switch step {
            case .flight(let f):
                guard let dep = f.departure.best else { omitted.append(step); continue }
                var item: [String: Any] = ["kind": "flight", "id": f.id.uuidString, "number": FlightStore.normalizedNumber(f.number),
                        "from": f.departure.code, "to": f.arrival.code, "fromCity": f.departure.displayCity, "toCity": f.arrival.displayCity,
                        "dep": iso.string(from: dep), "arr": iso.string(from: f.arrival.best ?? f.arrival.scheduled ?? dep),
                        "depTz": f.departure.tz.identifier, "arrTz": f.arrival.tz.identifier, "state": f.normalizedStatus.rawValue]
                // the airports' places (public), so the trip page can draw the route on a map
                if let c = f.departure.coordinate { item["fromLat"] = c.latitude; item["fromLon"] = c.longitude }
                if let c = f.arrival.coordinate { item["toLat"] = c.latitude; item["toLon"] = c.longitude }
                items.append(item)
            case .booking(let b):
                items.append(["kind": "stay", "type": b.kind.rawValue, "name": b.name, "city": b.city,
                              "start": TripDay.key(TravelBooking.dayIndex(b.start)), "end": TripDay.key(TravelBooking.dayIndex(b.end))])
            }
        }
        return (steps.count, items, omitted)
    }

    private static func sharedTrips() -> [[String: Any]] {
        TripPublication.selected(TripStore.shared.trips).map { trip -> [String: Any] in
            let items = tripItems(flights: TripStore.shared.flights(for: trip, in: FlightStore.shared),
                                  bookings: BookingStore.shared.bookings(for: trip)).items
            // the trip's last day: the public link ends a day after it, also when the trip has nothing in it yet
            return ["token": trip.shareToken ?? "", "name": trip.name, "end": TripDay.key(trip.lastDay), "items": items,
                    "tz": TimeZone.current.identifier]
        }
    }

    static func sync() async {
        pending?.cancel()
        pending = nil
        let id = UUID()
        syncID = id
        let source = moveSource
        let credential = serverToken
        let queue = revocations
        var status = 0
        var reply = Data()
        defer {
            if syncID == id, source == moveSource, credential == serverToken {
                shares.receive(source: queue.key, status: status, data: reply)
            }
        }
        // not while a file could not be read yet (phone not unlocked since it was switched on): the empty list would
        // take every flight and every shared page off the server. A silent push is one of the things that starts the
        // app in that state, so the files are tried again here.
        StoreLock.retry()
        guard !StoreLock.waiting else { return }
        guard isConfigured, let token = deviceToken, let url = endpoint(isGuest ? "/g/sync" : "/sync") else { return }
        let horizon = Date().addingTimeInterval(7 * 86400)
        let watched = FlightStore.shared.upcoming
            .filter { !$0.normalizedStatus.isFinal && ($0.departure.best ?? .distantFuture) < horizon }
        // A flight that has just landed or was cancelled stays in the list while it still counts as upcoming (landed:
        // 75 minutes, cancelled: until its departure time). The server still asks for the baggage belt, and it is the
        // one to say a cancellation this phone learnt first – with a server set up the phone posts no notice itself.
        let over: [Flight] = !serverKnowsOver ? [] : FlightStore.shared.upcoming
            .filter { $0.normalizedStatus.isFinal && ($0.departure.best ?? .distantFuture) < horizon }
        // A flight with a public status link is always sent – weeks ahead, and landed or cancelled until a day after
        // its arrival. The page lives from this list: it should say "landed", not "this link has expired".
        let listedIDs = Set((watched + over).map(\.id))
        let dayAgo = Date().addingTimeInterval(-86400)
        let linked = FlightStore.shared.flights.filter {
            $0.shareToken != nil && !listedIDs.contains($0.id) && ($0.arrival.best ?? $0.departure.best ?? .distantPast) > dayAgo
        }
        let flights = (watched + over + linked).compactMap(payload(for:))
        var body: [String: Any] = ["deviceToken": token, "flights": flights, "liveTokens": liveTokens, "lang": appLanguage,
                                   "clock12": DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false,
                                   "trips": sharedTrips()]
        let revoking = Array(queue.pending.prefix(200))
        if !revoking.isEmpty { body["revokedShares"] = revoking }
        let p = passes
        if let ticket = p.pass { body["relayTicket"] = ticket }
        let live = p.live.filter { liveTokens.values.contains($0.key) }
        if !live.isEmpty { body["liveTickets"] = live }
        // Your own server uses your own FlightAware key (sent only to the server you entered, over HTTPS) and your
        // AeroDataBox key for the real boarding status in the last hour before departure. An empty text takes a key
        // off the server again – when it was removed here, or its source was switched off. Nothing is said while the
        // keychain cannot be read: "not readable right now" is not "removed".
        if !isGuest, Secrets.readable("flightawareKey") {
            body["flightawareKey"] = FlightProvider.current != .aerodatabox ? FlightAware.apiKey : ""
        }
        if !isGuest, Secrets.readable("apiKey") {
            body["aerodataboxKey"] = FlightProvider.current != .flightaware ? Settings.apiKey : ""
        }
        // Connector for AI assistants: only a device where it was switched on or off says anything about it
        if !isGuest, let state = AssistantConnector.serverState { body["mcp"] = state }
        // What is set up, as yes/no – so an assistant helping through the connector can say what is still missing.
        // Never a key, an address or a name.
        if !isGuest {
            let d = UserDefaults.standard
            body["setup"] = [
                "flightaware": !FlightAware.apiKey.isEmpty, "aerodatabox": !Settings.apiKey.isEmpty,
                "mailbox": IMAPAccount.isConnected ? "imap" : OutlookAuth.shared.isConnected ? "microsoft" : "none",
                "aiKey": AIClient.hasKey, "calendar": CalendarSync.enabled, "deviceSync": DeviceSync.enabled,
                "name": !(d.string(forKey: "passengerName") ?? "").isEmpty, "homeAirport": !HotelRoute.homeAirport.isEmpty,
                "nerdMode": d.bool(forKey: AppMode.key), "reminders": Settings.reminders, "notifyChanges": Settings.notifyChanges,
                "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "",
                // the phone's time zone, so "today" on the server is the traveller's day and not the day in Greenwich
                "tz": TimeZone.current.identifier,
            ] as [String: Any]
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
            guard source == moveSource, credential == serverToken, syncID == id, !Task.isCancelled else { return }
            if followMove(data, response) { return }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            status = code
            reply = data
            if code == 200, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], json["ok"] as? Bool == true {
                if !revoking.isEmpty {
                    queue.confirm(revoking)
                    if revokesWaiting { scheduleSync() }
                }
                if let state = json["relay"] as? String { relayState = state }
                let knowsOver = json["over"] as? Bool ?? false
                if knowsOver != serverKnowsOver {
                    serverKnowsOver = knowsOver
                    // the list just sent was made without that knowledge: send it once more
                    if knowsOver { scheduleSync() }
                }
                // the relay took a pass back (its key changed): forget exactly that one – a newer pass that arrived
                // while this answer was on its way stays
                if let spent = json["renewRelayTicket"] as? String {
                    var p = passes
                    if p.pass == spent { p.pass = nil }
                    p.live = p.live.filter { $0.value != spent }
                    passes = p
                    DiagLog.add("push", "Ausweis für das Push-Relay ist abgelaufen – ein neuer wird angefordert")
                }
                lastStatus = String(localized: "Verbunden · \(watched.count) Flüge beobachtet")
            } else {
                lastStatus = code == 200 ? String(localized: "Unerwartete Antwort vom Server.") : APIError.http(code).localizedDescription
            }
        } catch {
            guard syncID == id, source == moveSource, credential == serverToken else { return }
            lastStatus = String(localized: "Server nicht erreichbar")
        }
    }

    /// Sends a test push via the server.
    static func test() async -> String {
        guard isConfigured else { return String(localized: "Server-Adresse und Token eintragen.") }
        guard let token = deviceToken else { return String(localized: "Noch kein Push-Token – Mitteilungen erlauben und App neu öffnen.") }
        let source = moveSource, credential = serverToken
        await sync()
        guard source == moveSource, credential == serverToken,
              let url = endpoint(isGuest ? "/g/test" : "/test") else { return String(localized: "Ungültige Adresse.") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["deviceToken": token, "lang": appLanguage])
        guard let (_, response) = try? await URLSession.shared.data(for: request, delegate: NoRedirects.shared) else { return String(localized: "Server nicht erreichbar.") }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return String(localized: "Test-Push gesendet – sollte gleich erscheinen.")
        case 401: return String(localized: "Token falsch.")
        case 502: return String(localized: "Server erreicht, aber Apple lehnt den Push ab (APNs-Schlüssel prüfen).")
        default: return String(localized: "Unerwartete Antwort vom Server.")
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushClient.didRegister(deviceToken) }
    }

    /// The relay's silent push with this phone's pass (nothing is shown)
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        let ticket = userInfo["relayTicket"] as? String
        let live = userInfo["relayLiveTicket"] as? [String: Any]
        guard ticket != nil || live != nil else { completionHandler(.noData); return }
        Task { @MainActor in
            if let ticket { PushClient.receivedRelayTicket(ticket) }
            if let live { PushClient.receivedRelayLiveTicket(live) }
            await PushClient.sync()
            completionHandler(.newData)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in PushClient.lastStatus = String(localized: "Push-Registrierung fehlgeschlagen: \(error.localizedDescription)") }
    }
}

extension Notification.Name {
    /// The server announced a new address (object: the host)
    static let serverMoved = Notification.Name("serverMoved")
}
