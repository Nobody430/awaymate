import Foundation
import UIKit

/// Keeps flights, trips and bookings in step between the user's own devices – through the user's own push server.
/// The server only stores one document; merging happens here: per entry the newest change wins,
/// deletions are remembered so a deleted entry doesn't come back from another device.
@MainActor
enum DeviceSync {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "deviceSync") && PushClient.isOwner }

    static var lastStatus: String? {
        get { UserDefaults.standard.string(forKey: "deviceSyncStatus") }
        set { UserDefaults.standard.set(newValue, forKey: "deviceSyncStatus") }
    }

    // MARK: Deletions (tombstones)

    private static let deletedKey = "syncDeleted"
    static var deleted: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: deletedKey) as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: deletedKey) }
    }

    /// Called by the stores whenever entries are deleted.
    static func noteDeleted(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        var d = deleted
        let now = Date().timeIntervalSince1970
        for id in ids { d[id.uuidString] = now }
        // forget deletions after half a year
        d = d.filter { now - $0.value < 180 * 86400 }
        deleted = d
        scheduleSync()
    }

    // MARK: Document

    struct Document: Codable {
        var flights: [Flight] = []
        var trips: [Trip] = []
        var bookings: [TravelBooking] = []
        var deleted: [String: Double] = [:]
        /// Format of the document. A build that reads a higher number than it writes only downloads:
        /// re-encoding would drop the fields it does not know.
        var version: Int? = nil
        /// What the traveller told the app about themselves – also so that an assistant can read and extend it
        var profile: Profile? = nil
        /// Public half of the lock for access notes (see AccessSeal). The server locks a door code an assistant
        /// stores with it; only the owner's devices hold the key that opens it.
        var accessKey: String? = nil
        static let current = 5      // 5: flights carry `edited`

        /// The only form uploaded. Personal items (including checks and notes) are local to each
        /// device. With consent, the reusable list goes through profile.essentials separately.
        var forUpload: Document {
            var outgoing = self
            outgoing.trips = trips.map(\.forSync)
            outgoing.bookings = bookings.map { var b = $0; b.access = nil; return b }
            return outgoing
        }
    }

    /// The personal profile as it travels: every field optional, so a partly filled one (written by an assistant
    /// before this device ever uploaded its own) only changes what it carries.
    struct Profile: Codable, Equatable {
        var aboutMe: String? = nil
        var answers: [String: String]? = nil
        var essentials: [TravelProfile.Essential]? = nil
        var modified: Date? = nil

        private static let stampKey = "profileModified"

        /// Whether the personal profile (free text, health answers, things for every packing list) goes to the server
        /// at all. Off unless the owner switches it on: then it stays on this phone only.
        static var shared: Bool { UserDefaults.standard.bool(forKey: "profileSync") }
        /// This device still has to take its profile off the server: once after the switch went off, and once after
        /// the update that introduced the switch. Afterwards a device that does not share leaves the server's copy
        /// alone – it may belong to another of the owner's devices that does share.
        static var removePending: Bool {
            // Nothing recorded yet: a device that had a profile before the switch existed takes it off the server
            // once. A fresh installation has put nothing there – it must not remove what another device shares on purpose.
            // The answer is decided once, at the first start of this build (see SkylogApp), and kept.
            get {
                let d = UserDefaults.standard
                if let known = d.object(forKey: "profileRemovePending") as? Bool { return known }
                let had = d.object(forKey: stampKey) != nil
                d.set(had, forKey: "profileRemovePending")
                return had
            }
            set { UserDefaults.standard.set(newValue, forKey: "profileRemovePending") }
        }

        /// The profile as it is on this device.
        static var local: Profile {
            Profile(aboutMe: Secrets.get("aboutMe"), answers: TravelProfile.answers,
                    essentials: TravelProfile.essentials, modified: UserDefaults.standard.object(forKey: stampKey) as? Date)
        }

        /// The user changed something on this device.
        static func touch() {
            UserDefaults.standard.set(Date(), forKey: stampKey)
            Task { @MainActor in DeviceSync.scheduleSync() }
        }

        /// Takes over a newer profile from another device or from an assistant.
        @MainActor
        func apply() -> Bool {
            let d = UserDefaults.standard
            guard let modified, modified > (d.object(forKey: Profile.stampKey) as? Date ?? .distantPast) else { return true }
            if let aboutMe, aboutMe != Secrets.get("aboutMe"), !Secrets.set(aboutMe, for: "aboutMe") { return false }
            if let answers, answers != TravelProfile.answers, !TravelProfile.storeAnswers(answers) { return false }
            if let essentials, essentials != TravelProfile.essentials {
                let known = Set(TravelProfile.essentials)
                let new = essentials.filter { !known.contains($0) }
                // Seed first so that even a failed disk write is retried next sync. Existing entries
                // are matched by name, so retrying a failed keychain write does not duplicate items.
                let items = new.map { PackItem(name: $0.name, category: $0.category, perDay: $0.perDay ? true : nil, personal: true) }
                guard TripStore.shared.addEssentials(items), TravelProfile.storeEssentials(essentials) else { return false }
            }
            d.set(modified, forKey: Profile.stampKey)
            NotificationCenter.default.post(name: .profileApplied, object: nil)
            return true
        }
    }

    /// From this moment on a deletion is final for its id. Before, an entry changed after its deletion came back
    /// (every automatic refresh counts as a change); entries that returned that way under the old rule are left alone.
    private static let finalDeletions: Double = 1_795_305_600   // 22 Nov 2026

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = .sortedKeys      // same content → same text, so "nothing changed" can be detected
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private static func stamp(_ d: Date?) -> Double { d?.timeIntervalSince1970 ?? 0 }

    /// The same as it travels? Dates go up in whole seconds, so a value changed on this device differs from its own
    /// copy on the server by fractions of a second – compared directly, the two would never count as equal.
    private static func sameSent<T: Encodable>(_ a: T, _ b: T) -> Bool {
        guard let x = try? encoder.encode(a), let y = try? encoder.encode(b) else { return false }
        return x == y
    }

    /// What a person typed on the flights (seat, notes, booking code) – that goes up at once, like an edited trip.
    private static func typed(_ flights: [Flight]) -> [String] {
        flights.map { "\($0.id.uuidString)|\($0.seat)|\($0.notes)|\($0.bookingReference ?? "")" }.sorted()
    }

    /// Newest version of each entry wins; an entry deleted after its last change stays deleted.
    static func merge(local: Document, remote: Document) -> Document {
        var out = Document()
        let gone = local.deleted.merging(remote.deleted) { max($0, $1) }
        out.deleted = gone
        func alive(_ id: UUID, _ modified: Date?) -> Bool {
            guard let gone = gone[id.uuidString] else { return true }
            return gone < finalDeletions && stamp(modified) > gone
        }
        // `prefer`: which of two copies with the very same time of change is taken, where that matters (the local
        // one otherwise)
        func combine<T: Identifiable>(_ a: [T], _ b: [T], modified: (T) -> Date?,
                                      prefer: (T, T) -> Bool = { _, _ in false }) -> [T] where T.ID == UUID {
            var byID: [UUID: T] = [:]
            var order: [UUID] = []
            for item in a + b {
                if let existing = byID[item.id] {
                    let new = stamp(modified(item)), old = stamp(modified(existing))
                    if new > old || (new == old && prefer(item, existing)) { byID[item.id] = item }
                } else {
                    byID[item.id] = item
                    order.append(item.id)
                }
            }
            return order.compactMap { byID[$0] }.filter { alive($0.id, modified($0)) }
        }
        out.flights = combine(local.flights, remote.flights, modified: { $0.modified ?? $0.lastUpdated })
        // Seat, notes and booking code are typed by a person or stored by an assistant; everything else changes with
        // every automatic refresh. The copy that loses as a whole still wins for these three when they were typed
        // later there – otherwise a refresh on the phone would silently undo what an assistant just stored.
        let localFlights = Dictionary(local.flights.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let remoteFlights = Dictionary(remote.flights.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        out.flights = out.flights.map { flight -> Flight in
            guard let here = localFlights[flight.id], let there = remoteFlights[flight.id] else { return flight }
            let later = stamp(here.edited) >= stamp(there.edited) ? here : there
            guard stamp(later.edited) > stamp(flight.edited) else { return flight }
            var f = flight
            f.seat = later.seat
            f.notes = later.notes
            f.bookingReference = later.bookingReference
            f.edited = later.edited
            f.modified = Date()
            return f
        }
        // A trip stored the old way (as moments) is turned into days by each device for itself, without counting as
        // a change. Where two copies of the same age differ in that, every device takes the same one: days rather
        // than moments, and of two the one that begins earlier (then the one that ends later) – so the devices end
        // up with one answer instead of each keeping its own.
        out.trips = combine(local.trips, remote.trips, modified: { $0.modified }, prefer: { new, old in
            let a = TripDay.isDay(new.start) && TripDay.isDay(new.end), b = TripDay.isDay(old.start) && TripDay.isDay(old.end)
            if a != b { return a }
            guard a else { return false }
            if new.firstDay != old.firstDay { return new.firstDay < old.firstDay }
            return new.lastDay > old.lastDay
        })
        let localTrips = Dictionary(local.trips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        out.trips = out.trips.map { $0.withLocalItems(from: localTrips[$0.id], essentials: TravelProfile.packItems) }
        // Always retain the current local code, including during the second merge after a PUT:
        // iCloud Keychain can have changed the code while the booking itself kept its timestamp.
        let localBookings = Dictionary(local.bookings.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        out.bookings = combine(local.bookings, remote.bookings, modified: { $0.modified }).map { booking in
            var b = booking
            b.access = localBookings[b.id]?.access
            return b
        }
        // the same flight entered on two devices independently: keep the better one
        var kept: [Flight] = []
        for f in out.flights.sorted(by: { stamp($0.modified ?? $0.lastUpdated) > stamp($1.modified ?? $1.lastUpdated) }) {
            if let i = kept.firstIndex(where: { FlightStore.isSameFlight($0, f) }) {
                // what the user typed into the copy that goes must not go with it
                let before = kept[i]
                if kept[i].notes.isEmpty { kept[i].notes = f.notes }
                if kept[i].seat.isEmpty { kept[i].seat = f.seat }
                if (kept[i].bookingReference ?? "").isEmpty { kept[i].bookingReference = f.bookingReference }
                // newer than the copy another device holds, so the carried-over text wins there too
                if kept[i] != before { kept[i].modified = Date() }
            } else {
                kept.append(f)
            }
        }
        out.flights = kept
        out.version = Document.current
        out.accessKey = AccessSeal.publicKey(known: remote.accessKey ?? local.accessKey)
        out.profile = profileForSync(local: local.profile, remote: remote.profile,
                                     share: Profile.shared, removePending: Profile.removePending)
        return out
    }

    /// Consent is per device. Revoke once, then leave another device's intentional upload intact.
    static func profileForSync(local: Profile?, remote: Profile?, share: Bool, removePending: Bool) -> Profile? {
        guard share else { return removePending ? nil : remote }
        func filled(_ p: Profile?) -> Bool {
            !(p?.aboutMe ?? "").isEmpty || !(p?.answers ?? [:]).isEmpty || !(p?.essentials ?? []).isEmpty
        }
        let here = stamp(local?.modified), there = stamp(remote?.modified)
        if there > here || (there == here && !filled(local) && filled(remote)) { return remote }
        return local ?? remote
    }

    // MARK: Sync

    /// A response, retry or follow-up may only affect the owner who began this operation.
    struct Destination: Equatable {
        let url: URL
        let token: String

        func validate(_ current: Destination?) throws {
            guard self == current else { throw CancellationError() }
        }
    }

    static var destination: Destination? {
        guard PushClient.isOwner, let url = PushClient.endpoint("/data") else { return nil }
        let token = PushClient.serverToken
        return token.isEmpty ? nil : Destination(url: url, token: token)
    }

    private static var pending: Task<Void, Never>?
    enum Reason: Equatable {
        case automatic, profileChanged, enabled, manual
        var canRestart: Bool { self == .enabled || self == .manual }
    }

    /// An edit during a request needs a fresh read when it completes. A newer profile decision
    /// supersedes any older restart request, never granting permission to restore deleted data.
    struct SyncQueue {
        private var running = false
        private(set) var pending: Reason?

        mutating func begin(_ reason: Reason) -> Bool {
            guard !running else {
                if pending == nil || reason != .automatic { pending = reason }
                return false
            }
            running = true
            return true
        }

        mutating func finish() -> Reason? {
            defer { running = false; pending = nil }
            return pending
        }
    }
    private static var queue = SyncQueue()
    private static var clearing = false
    private static var lastUpload: Date?

    /// Debounced sync after local changes.
    static func scheduleSync() {
        guard enabled, let owner = destination else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, owner == destination else { return }
            pending = nil  // later edits must not cancel an in-flight upload
            await sync()
        }
    }

    private struct Envelope: Decodable { let rev: Int; let data: String?; var cleared: Bool? = nil }

    /// Only an explicit action can restore a copy already absent at the initial fetch.
    @discardableResult
    static func sync(_ reason: Reason = .automatic) async -> Bool {
        guard enabled, !clearing, !StoreLock.waiting, let owner = destination, queue.begin(reason) else { return false }
        // iOS may freeze the app right after it goes to the background – ask for time to finish the request
        let background = UIApplication.shared.beginBackgroundTask(withName: "DeviceSync")
        defer {
            UIApplication.shared.endBackgroundTask(background)
            if let next = queue.finish(), owner == destination {
                Task { if owner == destination { await sync(next) } }
            }
        }
        do {
            var remote: Envelope
            do { remote = try await fetch(owner) } catch is URLError {
                // first request after the app was asleep often hits a dead connection: one quiet retry
                try await Task.sleep(for: .seconds(1))
                remote = try await fetch(owner)
            }
            // The copy was taken off the server on purpose (on any of the owner's devices): this device does not
            // put it back by itself. It switches its own sync off and says so.
            guard enabled, !clearing, owner == destination else { return false }
            let restart = reason.canRestart && queue.pending != .profileChanged && remote.cleared == true
            if remote.cleared == true, !restart {
                UserDefaults.standard.set(false, forKey: "deviceSync")
                lastStatus = String(localized: "Die Kopie auf dem Server wurde gelöscht. Der Abgleich ist auf diesem Gerät jetzt aus.")
                return false
            }
            BookingStore.shared.refreshAccess()
            for _ in 0..<3 {
                guard enabled, !clearing, owner == destination else { return false }
                if Profile.shared, !["aboutMe", "travelQuiz", "personalPacking"].allSatisfy({ Secrets.readable($0) }) {
                    throw AIClient.Failure(message: PersistenceFailure.keychainMessage)
                }
                let remoteDoc = try remote.data.flatMap { try decoder.decode(Document.self, from: Data($0.utf8)) } ?? Document()
                let local = Document(flights: FlightStore.shared.flights, trips: TripStore.shared.trips,
                                     bookings: BookingStore.shared.bookings, deleted: deleted, profile: Profile.shared ? Profile.local : nil)
                var merged = merge(local: local, remote: remoteDoc)
                // Door codes never stay on the server and are never taken from it: every booking keeps the code of
                // this device, whatever the server's copy says (a server build from before the lock, or anything
                // else that writes the document, cannot replace or remove one). What goes up carries no code.
                let waiting = Dictionary(remoteDoc.bookings.map { ($0.id, $0.accessSealed) }, uniquingKeysWith: { a, _ in a })
                // the notes that waited on this device before the merge
                let here = Dictionary(local.bookings.map { ($0.id, $0.accessSealed) }, uniquingKeysWith: { a, _ in a })
                var notices: [(id: UUID, sealed: String, body: String)] = []
                merged.bookings = merged.bookings.map { booking in
                    var b = booking
                    let own = b.access ?? ""
                    let theirs: String? = waiting[b.id] ?? nil
                    let ours: String? = here[b.id] ?? nil
                    // a note an assistant stored arrives locked; it must not get lost when this device's copy of the
                    // booking is the newer one
                    // It stays locked and waits: nothing an assistant stored replaces or removes a door code until
                    // the owner has seen it on the phone and said yes (the stay's page shows it).
                    if b.accessSealed == nil, let sealed = theirs, !AccessSeal.wasHandled(sealed) { b.accessSealed = sealed }
                    // A note this device took from a mail before it had synced does not push aside what waits on the
                    // server from an assistant (or what this device cannot open): that one stays.
                    if let kept = b.accessSealed, let sealed = theirs, sealed != kept, !AccessSeal.wasHandled(sealed),
                       AccessSeal.read(kept)?.origin == .mail, AccessSeal.read(sealed)?.origin != .mail {
                        b.accessSealed = sealed
                    }
                    // What was decided here does not wait any longer. This comes before the next step: a note of
                    // the server's copy that is done with here (decided, or replaced by a mail's newer word) must not
                    // stand in the way of the one this device still has to send.
                    if let sealed = b.accessSealed, AccessSeal.wasHandled(sealed) { b.accessSealed = nil }
                    // A note this device took from a mail and has not yet sent up must not get lost when the server's
                    // copy of the stay is the newer one (changed meanwhile by an assistant or another device) – unless
                    // the stay holds that very text here by now (accepted on another device, carried by the keychain).
                    if b.accessSealed == nil, let sealed = ours, AccessSeal.isUnsent(sealed), !AccessSeal.wasHandled(sealed),
                       AccessSeal.read(sealed)?.text != own {
                        b.accessSealed = sealed
                    }
                    // (not announced: a mail's note that says what this device holds already or what was decided
                    // here – another of the owner's devices read the same mail)
                    if let sealed = b.accessSealed, let note = AccessSeal.read(sealed),
                       !AccessSeal.isKnown(note.text, from: note.origin, stored: own, stay: b.id) {
                        // nor the very text that waited here already under this device's own lock
                        let before = ours.flatMap { $0 == sealed ? nil : AccessSeal.read($0) }
                        let repeated = note.origin == .mail && before?.origin == .mail && before?.text == note.text
                        if !repeated {
                            notices.append((b.id, sealed, AccessSeal.notice(note.origin, stay: b.name)))
                        }
                    }
                    // A note these steps changed on the copy that won the merge is a change of the stay like any
                    // other. Without a newer time the store would keep its own copy (same time, the other note), the
                    // server would hold a different one, and the sync would start again every few seconds without
                    // ever getting there; other devices holding the same time would not take the change either.
                    if b.accessSealed != booking.accessSealed { b.modified = Date() }
                    return b
                }
                let up = merged.forUpload
                DiagLog.detail("sync", "Stand Server rev \(remote.rev): \(remoteDoc.flights.count) Flüge, \(remoteDoc.bookings.count) Buchungen, Profil \(remoteDoc.profile == nil ? "nein" : "ja"), Schloss \(remoteDoc.accessKey == nil ? "nein" : "ja"); Vorschläge offen \(merged.bookings.filter { $0.accessSealed != nil }.count); Neustart \(restart)")
                // Safety net: a merge can only drop entries that were deleted on purpose
                let explained = merged.deleted.count
                guard merged.flights.count + explained >= local.flights.count / 2 else {
                    throw AIClient.Failure(message: String(localized: "Abgleich abgebrochen: das Ergebnis hätte zu viele Flüge entfernt."))
                }
                let text = String(decoding: try encoder.encode(up), as: UTF8.self)
                var unchanged = text == String(decoding: try encoder.encode(remoteDoc), as: UTF8.self)
                // written by a newer build: take what is there, upload nothing
                if (remoteDoc.version ?? 1) > Document.current { unchanged = true }
                // Live data of a flight in progress changes every minute: upload such changes at most every 5 minutes.
                // Added or removed entries, edited trips or bookings and a typed seat or note always go up at once.
                // So does the personal profile: switched off, it leaves the server with this very sync.
                if !unchanged, reason == .automatic, let last = lastUpload, Date().timeIntervalSince(last) < 5 * 60,
                   Set(merged.flights.map(\.id)) == Set(remoteDoc.flights.map(\.id)),
                   typed(merged.flights) == typed(remoteDoc.flights),
                   sameSent(up.trips, remoteDoc.trips), sameSent(up.bookings, remoteDoc.bookings),
                   merged.deleted == remoteDoc.deleted, sameSent(up.profile, remoteDoc.profile) {
                    unchanged = true
                }
                if !unchanged, let next = try await put(owner, rev: remote.rev, data: text, restart: restart) {
                    guard enabled, !clearing, owner == destination else { return false }
                    // A deletion that happened after our fetch always wins, even over an earlier tap.
                    if next.cleared == true {
                        UserDefaults.standard.set(false, forKey: "deviceSync")
                        lastStatus = String(localized: "Die Kopie auf dem Server wurde gelöscht. Der Abgleich ist auf diesem Gerät jetzt aus.")
                        return false
                    }
                    remote = next          // someone else was faster – merge again with their version
                    continue
                }
                guard enabled, !clearing, owner == destination else { return false }
                if !unchanged { lastUpload = Date() }
                // what the server holds now: these locked notes got there
                AccessSeal.sent((unchanged ? remoteDoc.bookings : up.bookings).compactMap(\.accessSealed))
                DiagLog.detail("sync", unchanged ? "nichts hochzuladen" : "hochgeladen, \(text.utf8.count) Bytes")
                // The upload took a moment. What was added, changed or deleted on this device meanwhile must survive:
                // merge once more with the stores as they are now instead of writing the older snapshot back.
                let now = Document(flights: FlightStore.shared.flights, trips: TripStore.shared.trips,
                                   bookings: BookingStore.shared.bookings, deleted: deleted, profile: Profile.shared ? Profile.local : nil)
                let settled = merge(local: now, remote: merged)
                guard FlightStore.shared.replaceAll(settled.flights),
                      TripStore.shared.replaceAll(settled.trips),
                      BookingStore.shared.replaceAll(settled.bookings) else {
                    throw AIClient.Failure(message: String(localized: "Abgleich im Moment nicht möglich – bitte später nochmal."))
                }
                for notice in notices where BookingStore.shared.bookings.contains(where: { $0.id == notice.id && $0.accessSealed == notice.sealed }) {
                    if AccessSeal.announce(notice.sealed) {
                        Notifier.post(id: "access-\(notice.id.uuidString)", title: String(localized: "Zugangshinweis prüfen"), body: notice.body)
                    }
                }
                // Folding duplicate bookings can itself add tombstones while applying the snapshot.
                deleted = settled.deleted.merging(deleted) { max($0, $1) }
                // "taken off the server" only counts when the copy that is there now really has no profile: the one
                // just stored, or the server's own when nothing was stored
                if Profile.shared {
                    if settled.profile?.apply() == false {
                        throw AIClient.Failure(message: String(localized: "Abgleich im Moment nicht möglich – bitte später nochmal."))
                    }
                } else if (unchanged ? remoteDoc.profile : up.profile) == nil {
                    Profile.removePending = false
                } else if Profile.removePending {
                    // The switch changed during PUT, or a newer document was read-only.
                    throw AIClient.Failure(message: String(localized: "Abgleich im Moment nicht möglich – bitte später nochmal."))
                }
                if settled.flights != merged.flights || settled.trips != merged.trips || settled.bookings != merged.bookings
                    || settled.deleted != merged.deleted { scheduleSync() }
                if !unchanged || merged.flights != local.flights || merged.bookings != local.bookings {
                    DiagLog.add("sync", "\(unchanged ? "geholt" : "gesendet"): \(merged.flights.count) Flüge (lokal vorher \(local.flights.count), Server \(remoteDoc.flights.count)), \(merged.trips.count) Reisen, \(merged.bookings.count) Buchungen, rev \(remote.rev)")
                }
                lastStatus = String(localized: "Abgeglichen \(Date().formatted(date: .abbreviated, time: .shortened)): \(merged.flights.count) Flüge, \(merged.trips.count) Reisen, \(merged.bookings.count) Buchungen")
                return true
            }
            throw AIClient.Failure(message: String(localized: "Abgleich im Moment nicht möglich – bitte später nochmal."))
        } catch {
            guard owner == destination else { return false }
            lastStatus = String(localized: "Abgleich fehlgeschlagen: \(error.localizedDescription)")
            DiagLog.add("sync", "FEHLER \(error.localizedDescription)")
            return false
        }
    }

    private static func send(_ method: String, to owner: Destination, body: Data? = nil) async throws -> (Data, URLResponse) {
        try owner.validate(destination)
        guard method == "DELETE" || (enabled && !clearing) else { throw CancellationError() }
        var r = URLRequest(url: owner.url)
        r.httpMethod = method
        r.timeoutInterval = 30
        r.setValue("Bearer \(owner.token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = body
        let result = try await URLSession.shared.data(for: r, delegate: NoRedirects.shared)
        try owner.validate(destination)
        return result
    }

    /// Removes the copy on the server and switches the sync off on this device. What is on the device stays.
    /// Returns what to tell the user.
    static func clearServer(_ target: Destination?) async -> String {
        guard !clearing, let owner = target, owner == destination else {
            return String(localized: "Abgleich im Moment nicht möglich – bitte später nochmal.")
        }
        clearing = true
        defer { clearing = false }
        do {
            let (_, response) = try await send("DELETE", to: owner)
            try owner.validate(destination)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { return String(localized: "Löschen fehlgeschlagen (Fehler \(code)).") }
            UserDefaults.standard.set(false, forKey: "deviceSync")
            lastStatus = nil
            return String(localized: "Auf dem Server gelöscht. Der Abgleich ist aus.")
        } catch {
            return error.localizedDescription
        }
    }

    private static func fetch(_ owner: Destination) async throws -> Envelope {
        let (data, response) = try await send("GET", to: owner)
        try owner.validate(destination)
        if PushClient.followMove(data, response) { throw APIError.http(410) }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw APIError.http(code) }
        return try JSONDecoder().decode(Envelope.self, from: data)
    }

    /// Returns nil when stored; the newer server version when someone else wrote in between.
    private static func put(_ owner: Destination, rev: Int, data text: String, restart: Bool) async throws -> Envelope? {
        let body = try JSONSerialization.data(withJSONObject: ["rev": rev, "data": text, "restart": restart] as [String: Any])
        let (data, response) = try await send("PUT", to: owner, body: body)
        try owner.validate(destination)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 409 { return try JSONDecoder().decode(Envelope.self, from: data) }
        guard code == 200 else { throw APIError.http(code) }
        return nil
    }
}

extension Notification.Name {
    /// A newer travel profile from another device or from an assistant was stored on this device.
    static let profileApplied = Notification.Name("profileApplied")
}
