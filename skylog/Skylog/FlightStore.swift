import Foundation
import CoreLocation
import Observation

@MainActor
@Observable
final class FlightStore {
    static let shared = FlightStore()

    private(set) var flights: [Flight] = []
    var isRefreshing = false
    var lastError: String?

    private let fileURL: URL
    private let pendingURL: URL
    @ObservationIgnored private var pendingWritable = true

    /// Flights found in new mails, waiting for the user's confirmation.
    private(set) var pending: [Flight] = []

    /// Keys ("LX92|2026-11-13") of suggestions the user ignored.
    private var ignoredKeys: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "ignoredMailFlights") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "ignoredMailFlights") }
    }

    private static func key(_ f: Flight) -> String { normalizedNumber(f.number) + "|" + f.date }

    /// Adds a suggestion; returns false if it was ignored before or already exists.
    @discardableResult
    func suggest(_ f: Flight) -> Bool {
        let k = Self.key(f)
        guard !ignoredKeys.contains(k), !pending.contains(where: { Self.key($0) == k }),
              !flights.contains(where: { Self.key($0) == k }) else { return false }
        return savePending(pending + [f])
    }

    func acceptPending(_ id: UUID) {
        guard var f = pending.first(where: { $0.id == id }) else { return }
        let replaced = f.replacesID
        f.replacesID = nil
        // Persist the flight before consuming its suggestion. Retrying the same suggestion is idempotent.
        let saved = replaced.map { rebook(f, replacing: $0) } ?? add(f)
        if saved { savePending(pending.filter { $0.id != id }) }
    }

    /// Stored upcoming flight that a new flight from a re-booking mail replaces:
    /// same booking code, not the same flight, same route or same origin/destination within 2 days.
    func rebookedFlight(for new: Flight, stillBooked: Set<String>) -> Flight? {
        // the whole code, not a part of it: otherwise a mail with the "code" E would fit every flight
        guard let ref = new.bookingReference?.uppercased(), ref.count >= 5 else { return nil }
        return flights.first { old in
            let inNotes = old.notes.uppercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { $0 == ref }
            guard !old.isPast, old.bookingReference?.uppercased() == ref || ((old.bookingReference ?? "").isEmpty && inNotes), !Self.isSameFlight(old, new),
                  !stillBooked.contains(Self.normalizedNumber(old.number) + "|" + old.date) else { return false }
            let days = abs(old.sortDate.timeIntervalSince(new.sortDate)) / 86400
            let sameFrom = old.departure.code == new.departure.code, sameTo = old.arrival.code == new.arrival.code
            return (sameFrom && sameTo && days <= 3) || ((sameFrom || sameTo) && days <= 2)
        }
    }

    /// The flight that took the place of one that vanished in a sync, when the re-booking was handled on another
    /// device: new in the merged list, with the vanished flight's booking code, and on the same route or from or to
    /// the same airport within a few days – the rule a re-booking is recognised by on the device that handles it.
    private static func replacement(for old: Flight, in merged: [Flight], known: [UUID: Flight]) -> Flight? {
        merged.first { new in
            guard known[new.id] == nil, let ref = new.bookingReference?.uppercased(), ref.count >= 5 else { return false }
            let inNotes = old.notes.uppercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { $0 == ref }
            guard old.bookingReference?.uppercased() == ref || ((old.bookingReference ?? "").isEmpty && inNotes) else { return false }
            let days = abs(old.sortDate.timeIntervalSince(new.sortDate)) / 86400
            let sameFrom = old.departure.code == new.departure.code, sameTo = old.arrival.code == new.arrival.code
            return (sameFrom && sameTo && days <= 3) || ((sameFrom || sameTo) && days <= 2)
        }
    }

    // MARK: Connections

    /// The next own flight leaving from this flight's arrival airport within 24 h.
    func connection(after f: Flight) -> Flight? {
        guard let arr = f.arrival.best ?? f.arrival.scheduled else { return nil }
        return flights.filter { o in
            guard o.id != f.id, o.departure.code == f.arrival.code, o.normalizedStatus != .canceled,
                  let dep = o.departure.best ?? o.departure.scheduled else { return false }
            return dep > arr.addingTimeInterval(-3 * 3600) && dep < arr.addingTimeInterval(24 * 3600)
                && (o.departure.scheduled ?? dep) > (f.departure.scheduled ?? arr)
        }
        .min { ($0.departure.best ?? $0.sortDate) < ($1.departure.best ?? $1.sortDate) }
    }

    /// Minutes between landing and the connecting departure (can be negative).
    static func layoverMinutes(_ f: Flight, _ next: Flight) -> Int? {
        guard let arr = f.arrival.best, let dep = next.departure.best else { return nil }
        return Int(dep.timeIntervalSince(arr) / 60)
    }

    /// Warns when a delay eats up the connection time (once per 15-minute step).
    /// The next leg under the same flight number from where this one lands: normally the same aircraft.
    static func isThroughFlight(_ a: Flight, _ b: Flight) -> Bool {
        normalizedNumber(a.number) == normalizedNumber(b.number) && a.arrival.code == b.departure.code && a.arrival.code != "???"
    }

    private func checkConnection(_ id: UUID, notify: Bool) {
        guard var f = flight(id), !f.normalizedStatus.isFinal, let next = connection(after: f),
              !Self.isThroughFlight(f, next),          // the same plane flies on – no connection to miss
              let layover = Self.layoverMinutes(f, next), let planned = f.arrival.scheduled.flatMap({ s in
                  next.departure.scheduled.map { Int($0.timeIntervalSince(s) / 60) } }) else { return }
        guard layover < 75, layover <= planned - 15, layover + 15 <= (f.warnedLayover ?? Int.max) else { return }
        f.warnedLayover = layover
        let text = layover < 0 ? String(localized: "Anschluss \(next.number) wird voraussichtlich verpasst")
            : String(localized: "Nur noch \(layover) Min. zum Umsteigen auf \(next.number) in \(f.arrival.code)")
        f.log(text)
        guard update(f) else { return }
        if notify && Settings.notifyChanges {
            Notifier.post(id: "\(id)-connection", title: String(localized: "\(f.number): Anschluss wird knapp"),
                          body: text + String(localized: " (geplant waren \(planned) Min.). Sprich früh mit der Crew oder dem Transfer-Schalter."))
        }
    }

    func ignorePending(_ id: UUID) {
        guard let i = pending.firstIndex(where: { $0.id == id }) else { return }
        let f = pending[i]
        guard savePending(pending.filter { $0.id != id }) else { return }
        ignoredKeys.insert(Self.key(f))
    }

    @discardableResult
    private func savePending(_ next: [Flight]) -> Bool {
        guard write(next, to: pendingURL, allowed: pendingWritable) else { return false }
        pending = next
        return true
    }

    init(directory: URL = .documentsDirectory) {
        fileURL = directory.appending(path: "flights.json")
        pendingURL = directory.appending(path: "pending.json")
        load()
        fillAirports()
    }

    // MARK: Queries

    var upcoming: [Flight] { flights.filter { !$0.isPast }.sorted { $0.sortDate < $1.sortDate } }
    var past: [Flight] { flights.filter { $0.isPast }.sorted { $0.sortDate > $1.sortDate } }

    func flight(_ id: UUID) -> Flight? { flights.first { $0.id == id } }

    /// Duplicates among the stored flights (keeps the best entry of each group).
    var duplicates: [Flight] {
        var keep: [Flight] = []
        var dupes: [Flight] = []
        for f in flights.sorted(by: { Self.quality($0) > Self.quality($1) }) {
            if keep.contains(where: { Self.isSameFlight($0, f) }) { dupes.append(f) } else { keep.append(f) }
        }
        return dupes
    }

    @discardableResult
    func removeDuplicates() -> Int {
        let ids = Set(duplicates.map(\.id))
        guard !ids.isEmpty else { return 0 }
        let plan = makePlan(flights.filter { !ids.contains($0.id) })
        guard plan.removedCount == 0, commitImport(plan) else { return 0 }
        return ids.count
    }

    func contains(number: String, date: Date) -> Bool {
        let d = Fmt.apiDate.string(from: date)
        let n = Self.normalizedNumber(number)
        return flights.contains { $0.date == d && Self.normalizedNumber($0.number) == n }
    }

    /// One spelling for display: "lx092", "LX92", "LX 92" → "LX 92" (airline code, space, number without leading zeros).
    nonisolated static func displayNumber(_ n: String) -> String {
        let t = n.replacingOccurrences(of: " ", with: "").uppercased()
        let rest = t.dropFirst(2)
        guard t.count > 2, t.count <= 7, t.prefix(2).contains(where: \.isLetter),
              let first = rest.first, first.isNumber,
              rest.dropLast().allSatisfy(\.isNumber), rest.last.map({ $0.isNumber || $0.isLetter }) == true else { return n }
        let digits = rest.drop { $0 == "0" }
        return String(t.prefix(2)) + " " + (digits.isEmpty ? "0" : String(digits))
    }

    private static func tidied(_ flight: Flight) -> Flight {
        var f = flight
        f.number = displayNumber(f.number)
        // flights an assistant or a mail brought in often carry only the airport code: fill in place, city and time zone
        // from what is known (bundled list, earlier live lookups); fillAirports() asks the live sources for the rest
        f.departure = filled(f.departure)
        f.arrival = filled(f.arrival)
        return f
    }

    /// Codes asked about in this run of the app, so a code no source knows is not asked again and again
    @ObservationIgnored private var askedAirports: Set<String> = []

    /// Codes no source knew, with the time they were asked (seconds since 1970). Kept beyond this run of the app: it
    /// starts many times a day, also in the background, and every start asked the paid sources about the same
    /// unknown codes again. Only for an hour: a request that failed (no network) looks the same as "unknown", and
    /// a flight added offline should not stay without place and time zone for a day.
    private static let airportMissPause: Double = 3600
    private static var airportMisses: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "airportMisses") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "airportMisses") }
    }

    /// Airports without a place on the map are looked up live (FlightAware or AeroDataBox) and filled in.
    func fillAirports() {
        // a code nobody knew is asked again an hour later at the earliest
        let recently = Date().timeIntervalSince1970 - Self.airportMissPause
        let unknownToday = Set(Self.airportMisses.filter { $0.value > recently }.keys)
        let codes = Set(flights.flatMap { [$0.departure, $0.arrival] }
            .filter { $0.coordinate == nil }
            .compactMap { $0.iata ?? $0.icao }
            .filter { !askedAirports.contains($0.uppercased()) && !unknownToday.contains($0.uppercased()) })
        guard !codes.isEmpty else { return }
        askedAirports.formUnion(codes.map { $0.uppercased() })
        Task {
            var found = false
            var unknown: [String] = []
            for code in codes {
                if let info = await AirportLookup.info(code), info.located {
                    found = true
                    DiagLog.add("airport", "\(code) live gefunden: \(info.city ?? "–")")
                } else if FlightAware.hasKey || Settings.hasKey {
                    // only when a source could be asked at all: without a key nothing was spent and nothing is known
                    unknown.append(code.uppercased())
                }
            }
            if !unknown.isEmpty {
                let asked = Date().timeIntervalSince1970
                var misses = Self.airportMisses.filter { asked - $0.value < Self.airportMissPause }
                for code in unknown { misses[code] = asked }
                Self.airportMisses = misses
            }
            guard found else { return }
            let refreshed = flights.map(Self.tidied)
            if refreshed != flights { save(refreshed) }
        }
    }

    private static func filled(_ e: FlightEndpoint) -> FlightEndpoint {
        guard e.coordinate == nil || (e.city ?? "").isEmpty || e.timeZone == nil,
              let code = e.iata ?? e.icao, let info = AirportLookup.knownInfo(code) else { return e }
        var e = e
        if e.coordinate == nil, let lat = info.lat, let lon = info.lon { e.lat = lat; e.lon = lon }
        if (e.city ?? "").isEmpty { e.city = info.city }
        if (e.name ?? "").isEmpty { e.name = info.name }
        if (e.countryCode ?? "").isEmpty { e.countryCode = info.countryCode }
        if e.timeZone == nil { e.timeZone = info.timeZone }
        return e
    }

    // MARK: Mutations

    /// "lx 092" → "LX92"
    nonisolated static func normalizedNumber(_ n: String) -> String {
        let t = n.replacingOccurrences(of: " ", with: "").uppercased()
        guard t.count > 2 else { return t }
        let digits = t.dropFirst(2).drop { $0 == "0" }
        return String(t.prefix(2)) + (digits.isEmpty ? "0" : String(digits))
    }

    /// Same flight: same number + date, or a codeshare (same route, departure within 60 min / same day without times).
    static func isSameFlight(_ a: Flight, _ b: Flight) -> Bool {
        if normalizedNumber(a.number) == normalizedNumber(b.number) && a.date == b.date {
            // Same number on the same day from another airport is another leg (LX 92: ZRH→GRU and GRU→EZE), not a duplicate.
            let known = a.departure.code != "???" && b.departure.code != "???"
            return !known || a.departure.code == b.departure.code
        }
        guard a.departure.code == b.departure.code, a.arrival.code == b.arrival.code,
              a.departure.code != "???", a.arrival.code != "???" else { return false }
        if let da = a.departure.scheduled, let db = b.departure.scheduled { return abs(da.timeIntervalSince(db)) < 3600 }
        return a.date == b.date
    }

    /// Prefer the entry with live data, then with times.
    private static func quality(_ f: Flight) -> Int {
        (f.lastUpdated != nil ? 2 : 0) + (f.departure.scheduled != nil ? 1 : 0)
    }

    /// `typed`: entered by the owner in the form, not read from a mail or a data source.
    @discardableResult
    func add(_ flight: Flight, typed entered: Bool = false) -> Bool {
        var next = flights
        Self.insert(flight, into: &next, typed: entered)
        guard next != flights else { return true }
        guard save(next) else { return false }
        if let saved = next.first(where: { Self.isSameFlight($0, flight) }) { added([saved]) }
        return true
    }

    /// Build a candidate list in memory. A merge must not trigger disk or network operations.
    private static func insert(_ flight: Flight, into flights: inout [Flight], typed entered: Bool = false) {
        var f = Self.tidied(flight)
        f.modified = Date()
        f.fixAirlineName()
        if let i = flights.firstIndex(where: { Self.isSameFlight($0, f) }) {
            guard Self.quality(f) >= Self.quality(flights[i]) else {
                // The better existing entry stays – but a seat, a note or a booking code the owner typed into the form
                // a moment ago is not thrown away where the stored entry has none. Only what was typed: a mail must
                // not be able to put a booking code of its own onto a flight that is there already.
                guard entered else { return }
                var kept = flights[i]
                if kept.seat.isEmpty { kept.seat = f.seat }
                if kept.notes.isEmpty { kept.notes = f.notes }
                if (kept.bookingReference ?? "").isEmpty, !(f.bookingReference ?? "").isEmpty { kept.bookingReference = f.bookingReference }
                if kept != flights[i] {
                    kept.modified = f.modified
                    kept.edited = f.modified
                    flights[i] = kept
                }
                return
            }
            let old = flights[i]
            f.id = old.id
            // A booking code the stored entry has stays, unless the owner typed another one into the form. A mail must
            // not be able to put a code of its own onto a flight that is there already – neither into the field nor,
            // as a note, next to it: a cancellation mail counts only when it names the flight's code.
            let had = (old.bookingReference ?? "").trimmingCharacters(in: .whitespaces)
            let brought = (f.bookingReference ?? "").trimmingCharacters(in: .whitespaces)
            let foreign = !entered && !had.isEmpty && !brought.isEmpty && had.uppercased() != brought.uppercased()
            f.notes = old.notes.isEmpty && !foreign ? f.notes : old.notes
            f.seat = old.seat.isEmpty ? f.seat : old.seat
            // what the stored entry carried and the new record cannot know stays: its public link, its booking code …
            if f.shareToken == nil { f.shareToken = old.shareToken }
            if brought.isEmpty || foreign { f.bookingReference = old.bookingReference }
            // … and the stamp of the last typed change. A note or booking code that comes new with this record counts as one.
            let typed = f.notes != old.notes || f.seat != old.seat || f.bookingReference != old.bookingReference
            f.edited = typed ? f.modified : old.edited
            flights[i] = f
        } else {
            flights.append(f)
        }
    }

    private func added(_ entries: [Flight]) {
        let keys = Set(entries.map(Self.key))
        if !Self.dismissed.isDisjoint(with: keys) { Self.dismissed.subtract(keys) }
        for f in entries { Notifier.scheduleReminders(for: f) }
        DeviceSync.scheduleSync()
        fillAirports()
    }

    /// A rebooking, including one accepted from the suggestion list, replaces its predecessor in one write.
    @discardableResult
    func rebook(_ flight: Flight, replacing oldID: UUID) -> Bool {
        guard let old = self.flight(oldID) else { return add(flight) }
        var next = flights.filter { $0.id != oldID }
        Self.insert(flight, into: &next)
        guard let saved = next.first(where: { Self.isSameFlight($0, flight) }), save(next) else { return false }
        if saved.id != oldID {
            FlightDocs.move(from: oldID, to: saved.id)
            removed([old])
        }
        added([saved])
        return true
    }

    struct ImportPlan {
        fileprivate let before: [Flight]
        fileprivate let after: [Flight]
        fileprivate let removed: [Flight]
        fileprivate let destinations: [UUID: UUID]
        var count: Int { after.count }
        var removedCount: Int { removed.count - destinations.count }
    }

    /// Reuse the identity (and therefore documents and public link) of each matching flight. Resolve any
    /// duplicates' document destinations before the confirmation. Never treat an empty result as a deletion.
    func prepareImport(_ incoming: [Flight], replacing: Bool) -> ImportPlan? {
        guard !incoming.isEmpty else { return nil }
        var next = replacing ? [] : flights
        for entry in incoming {
            let f = Self.tidied(entry)
            if replacing {
                guard f.departure.coordinate != nil, f.arrival.coordinate != nil else { return nil }
                if !next.contains(where: { Self.isSameFlight($0, f) }),
                   let existing = flights.first(where: { Self.isSameFlight($0, f) }),
                   !next.contains(where: { $0.id == existing.id }) { next.append(existing) }
            }
            Self.insert(f, into: &next)
        }
        return makePlan(next)
    }

    private func makePlan(_ entries: [Flight]) -> ImportPlan {
        var next = entries
        let kept = Set(next.map(\.id))
        let gone = flights.filter { !kept.contains($0.id) }
        var destinations: [UUID: UUID] = [:]
        for old in gone {
            guard let i = next.firstIndex(where: { Self.isSameFlight($0, old) }) else { continue }
            destinations[old.id] = next[i].id
            // When duplicates collapse, the entry with live data may lack the owner's personal details.
            let before = next[i]
            if next[i].seat.isEmpty { next[i].seat = old.seat }
            if next[i].notes.isEmpty { next[i].notes = old.notes }
            if (next[i].bookingReference ?? "").isEmpty { next[i].bookingReference = old.bookingReference }
            if next[i] != before { next[i].edited = Date() }
            if next[i].shareToken == nil { next[i].shareToken = old.shareToken }
            if next[i] != before { next[i].modified = Date() }
        }
        return ImportPlan(before: flights, after: next, removed: gone, destinations: destinations)
    }

    func commitImport(_ plan: ImportPlan) -> Bool {
        guard !Task.isCancelled, plan.before == flights, !plan.after.isEmpty else { return false }
        let before = Dictionary(flights.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let changed = plan.after.filter { before[$0.id] != $0 }
        guard !Task.isCancelled, save(plan.after) else { return false }
        removed(plan.removed)
        for old in plan.removed {
            if let target = plan.destinations[old.id] {
                FlightDocs.move(from: old.id, to: target)
            } else {
                FlightDocs.removeAll(for: old.id)
            }
        }
        added(changed)
        return true
    }

    @discardableResult
    func update(_ flight: Flight) -> Bool {
        guard let i = flights.firstIndex(where: { $0.id == flight.id }) else { return false }
        var f = Self.tidied(flight)
        f.modified = Date()
        // The stamp of the last typed change: set when one of the three really changed, kept otherwise. A refresh
        // builds the flight anew from the data source's record, which has no stamp – without this the sync would
        // take the older seat or note of another device for the newer one.
        let typed = f.seat != flights[i].seat || f.notes != flights[i].notes || f.bookingReference != flights[i].bookingReference
        f.edited = typed ? f.modified : (f.edited ?? flights[i].edited)
        var next = flights
        next[i] = f
        guard save(next) else { return false }
        Task { await LiveFlight.update(f) }
        return true
    }

    /// Result of a sync with the other devices.
    @discardableResult
    func replaceAll(_ merged: [Flight]) -> Bool {
        let merged = merged.map(Self.tidied)
        guard merged != flights else { return true }
        let previous = flights
        guard save(merged) else { return false }
        let before = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for f in previous where !merged.contains(where: { $0.id == f.id }) {
            Notifier.cancelReminders(for: f)
            // its documents are kept on this phone only: along to the entry it was folded into or re-booked to on
            // another device, otherwise gone with it
            if let kept = merged.first(where: { Self.isSameFlight($0, f) }) ?? Self.replacement(for: f, in: merged, known: before) {
                FlightDocs.move(from: f.id, to: kept.id)
            } else {
                FlightDocs.removeAll(for: f.id)
            }
        }
        // Gone because it was deleted on another device or by an assistant: remembered like a flight deleted here, or
        // the next mail about it would bring it back. Not when the flight is still there as another entry (two entries
        // folded into one, another leg under the same number). And only flights still ahead, the ones the next mails
        // are about: a long history wiped on another device would otherwise push the real entries out of the list.
        let goneForGood = previous.filter { f in
            !f.isPast && !merged.contains(where: { $0.id == f.id || Self.key($0) == Self.key(f) || Self.isSameFlight($0, f) })
        }
        if !goneForGood.isEmpty { Self.dismissed.formUnion(goneForGood.map { Self.dismissKey($0.number, $0.date) }) }
        for f in merged where before[f.id] != f { Notifier.scheduleReminders(for: f) }
        fillAirports()
        return true
    }

    /// Flights the owner deleted (number and day): a later mail about them does not bring them back by itself.
    static var dismissed: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "dismissedFlights") ?? []) }
        set {
            // Kept in the order the flights were deleted, so that a full list loses its oldest entries – sorted by
            // name it lost the ones early in the alphabet, however recently they were deleted.
            let stored = UserDefaults.standard.stringArray(forKey: "dismissedFlights") ?? []
            let kept = stored.filter { newValue.contains($0) }
            let added = newValue.subtracting(kept).sorted()
            // a plain array: a slice is no settings value and stops the app
            UserDefaults.standard.set(Array((kept + added).suffix(300)), forKey: "dismissedFlights")
        }
    }
    static func dismissKey(_ number: String, _ day: String) -> String { normalizedNumber(number) + "|" + day }

    /// `dismiss`: the owner deleted them, so a later mail must not bring them back. Not for a flight the app itself
    /// replaces (a re-booking) or folds away (a duplicate): the airline may put the traveller back on it.
    @discardableResult
    func delete(_ ids: [UUID], dismiss: Bool = true) -> Bool {
        let selected = Set(ids)
        let gone = flights.filter { selected.contains($0.id) }
        guard !gone.isEmpty else { return true }
        guard save(flights.filter { !selected.contains($0.id) }) else { return false }
        if dismiss {
            Self.dismissed.formUnion(gone.map(Self.key))
            gone.forEach { FlightDocs.removeAll(for: $0.id) }
        }
        removed(gone)
        return true
    }

    /// Only called once the new list is on disk. A folded duplicate may still share its link with another entry.
    private func removed(_ gone: [Flight]) {
        for f in gone {
            Notifier.cancelReminders(for: f)
            attempts[f.id] = nil
            inboundAttempts[f.id] = nil
            positionQueries[f.id] = nil
        }
        for link in Set(gone.compactMap(\.shareToken)) where !flights.contains(where: { $0.shareToken == link }) {
            PushClient.revokeShare(link)
        }
        DeviceSync.noteDeleted(gone.map(\.id))
    }

    /// Flights without times and without resolvable airports (typically false matches from mail import).
    var incomplete: [Flight] {
        flights.filter { f in
            f.departure.scheduled == nil && f.departure.best == nil &&
            (f.departure.coordinate == nil || f.arrival.coordinate == nil)
        }
    }

    @discardableResult
    func removeIncomplete() -> Int {
        let ids = incomplete.map(\.id)
        return delete(ids) ? ids.count : 0
    }

    @discardableResult
    func deleteAll() -> Bool {
        let gone = flights
        guard save([]) else { return false }
        Self.dismissed.formUnion(gone.filter { !$0.isPast }.map(Self.key))
        gone.forEach { FlightDocs.removeAll(for: $0.id) }
        removed(gone)
        return true
    }

    // MARK: Refresh

    /// Failed refreshes back off (5, 10, 20 … 60 min) instead of being retried every minute.
    @ObservationIgnored private var attempts: [UUID: (last: Date, fails: Int)] = [:]
    @ObservationIgnored private var inFlight: Set<UUID> = []
    @ObservationIgnored private var liveBusy: Set<UUID> = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var inboundAttempts: [UUID: Date] = [:]
    @ObservationIgnored private var positionQueries: [UUID: Date] = [:]
    @ObservationIgnored private var ratePausedUntil = Date.distantPast

    /// Picks the right record: same route, not cancelled if possible, closest to the known departure time.
    private static func pick(_ results: [Flight], for cur: Flight) -> Flight? {
        var c = results.filter { $0.departure.code == cur.departure.code }
        // One flight number can have several legs a day (LX 92: ZRH→GRU and GRU→EZE). If none of the records
        // starts where this flight starts, it is another leg: keep what we have instead of taking over its route.
        if c.isEmpty {
            guard cur.departure.code == "???" || cur.departure.code.isEmpty else { return nil }
            c = results
        }
        let sameArr = c.filter { $0.arrival.code == cur.arrival.code }
        if !sameArr.isEmpty { c = sameArr }
        let alive = c.filter { $0.normalizedStatus != .canceled }
        if !alive.isEmpty { c = alive }
        guard let ref = cur.departure.scheduled else { return c.first }
        return c.min { abs(($0.departure.scheduled ?? .distantFuture).timeIntervalSince(ref)) < abs(($1.departure.scheduled ?? .distantFuture).timeIntervalSince(ref)) }
    }

    func refresh(_ id: UUID, notify: Bool = true) async throws {
        guard let before = flight(id), !inFlight.contains(id) else { return }
        inFlight.insert(id)
        defer { inFlight.remove(id) }
        let date = Fmt.apiDate.date(from: before.date) ?? before.sortDate
        let results: [Flight]
        do {
            results = try await FlightData.search(number: before.number, date: date, stored: before)
        } catch {
            // No network (in the air, in a tunnel) says nothing about the flight: it does not lengthen the wait. After
            // four tries without network the next one came 40 minutes later – a quarter of an hour after landing.
            let offline = error is URLError
            attempts[id] = (Date(), offline ? 0 : (attempts[id]?.fails ?? 0) + 1)
            let cancelled = (error as? URLError)?.code == .cancelled
            let note = cancelled ? "abgebrochen" : offline ? "ohne Netz" : "Versuch \(attempts[id]?.fails ?? 1)"
            DiagLog.add("refresh", "\(before.number) FEHLER \(error.localizedDescription) (\(note))")
            throw error
        }
        // The flight may have changed (ADS-B, notes, seat) or been deleted while we were waiting
        guard let cur = flight(id) else { attempts[id] = nil; return }
        guard let picked = Self.pick(results, for: cur) else {
            // An answer without this flight's own leg cost a lookup like any other and will look the same a minute
            // later: wait longer each time, as after "not found". Otherwise the flight was asked again on every pass.
            attempts[id] = (Date(), (attempts[id]?.fails ?? 0) + 1)
            DiagLog.add("refresh", "\(cur.number) \(cur.departure.code)→\(cur.arrival.code): kein passender Abschnitt unter \(results.count) Treffern (\(results.map { $0.departure.code + "→" + $0.arrival.code }.joined(separator: ", "))) – unverändert gelassen")
            return
        }
        attempts[id] = nil
        var new = FlightData.merge(picked, with: cur)
        new.id = cur.id
        new.number = cur.number          // keep the booked (codeshare) number
        new.notes = cur.notes
        new.seat = cur.seat
        new.date = cur.date
        new.inbound = cur.inbound
        new.lastUpdated = Date()
        // The stored destination stays. A record of the same number that ends elsewhere (another leg of a through
        // flight) must not rewrite it; only a diversion may.
        let sameAirport = new.arrival.code == cur.arrival.code
            || (cur.arrival.iata != nil && cur.arrival.iata == new.arrival.iata) || (cur.arrival.icao != nil && cur.arrival.icao == new.arrival.icao)
        // The landing time this answer knows for the stored destination (used for the times further down)
        var landing = picked.arrival.runway
        if cur.arrival.code != "???", !cur.arrival.code.isEmpty, !sameAirport, new.normalizedStatus != .diverted {
            DiagLog.add("refresh", "\(cur.number): Ziel bleibt \(cur.arrival.code) (Quelle meldet \(new.arrival.code))")
            new.arrival = cur.arrival
            // A flight stored in one piece (ZRH→EZE) but flown with a stop and listed in parts (ZRH→GRU, GRU→EZE): the
            // record is the first part, and its landing is the stop – the traveller is still on the way. Taken as it is,
            // the flight counted as landed there, "welcome to Buenos Aires" was sent and tracking ended.
            // Only a record that clearly ends somewhere else counts as a stop: another airport of the same place
            // (Basel is listed as BSL and as MLH) is the end of the flight, and there nothing changes.
            var stop = false
            if let stored = cur.arrival.coordinate, let reported = picked.arrival.coordinate {
                stop = Geo.distanceKm(stored, reported) > 100
            }
            if stop {
                landing = nil
                if new.normalizedStatus == .arrived {
                    // "Landed" is only true once the part that leaves later and ends at the stored destination says so.
                    let lastPart = results.first { r in
                        guard let ours = picked.departure.scheduled, let later = r.departure.scheduled else { return false }
                        return later > ours && r.arrival.code == cur.arrival.code
                    }
                    if let lastPart, lastPart.normalizedStatus == .arrived {
                        new.arrival = FlightData.merge(lastPart, with: cur).arrival
                        landing = lastPart.arrival.runway
                    } else {
                        new.status = "EnRoute"
                    }
                }
            }
        }
        // Trust order for times: FlightAware first. When it is briefly unreachable and AeroDataBox steps in, its
        // estimates must not replace FlightAware's fresh ones (they differed by half an hour and flipped back).
        // Actual times it knows and FlightAware did not yet are taken; after 45 min without FlightAware it takes over.
        if picked.timesSource == "aerodatabox", cur.timesSource == "flightaware", FlightProvider.current == .both,
           let trusted = cur.timesAt, Date().timeIntervalSince(trusted) < 45 * 60 {
            for (path, actual) in [(\Flight.departure, picked.departure.runway), (\Flight.arrival, landing)] {
                new[keyPath: path].scheduled = cur[keyPath: path].scheduled ?? new[keyPath: path].scheduled
                new[keyPath: path].revised = cur[keyPath: path].revised
                new[keyPath: path].predicted = cur[keyPath: path].predicted
                new[keyPath: path].runway = cur[keyPath: path].runway ?? actual
            }
            new.timesSource = cur.timesSource
            new.timesAt = cur.timesAt
            DiagLog.add("quelle", "\(cur.number): Zeiten bleiben von FlightAware (AeroDataBox nur als Ersatz)")
        } else {
            new.timesAt = Date()
        }
        new.fixAirlineName()
        if let p = new.lastPosition, !new.isPlausible(p), !Flight.hasNoCoordinates(p) { new.lastPosition = nil }
        // No fresh airport data this time: keep the airport's gate instead of flipping back to the other source's
        if picked.adbGate == nil, let g = cur.adbGate, new.departure.runway == nil {
            new.gateConflict = (picked.departure.gate != nil && picked.departure.gate != g) ? picked.departure.gate : nil
            new.departure.gate = g
        }

        // Never fall back behind what live data already detected (takeoff / landing)
        let curStatus = cur.normalizedStatus, newStatus = new.normalizedStatus
        if (curStatus == .arrived || cur.arrival.runway != nil) && !newStatus.isFinal {
            new.status = "Arrived"
            new.arrival.runway = new.arrival.runway ?? cur.arrival.runway
            new.departure.runway = new.departure.runway ?? cur.departure.runway
        } else if curStatus.isAirborne && !newStatus.isAirborne && !newStatus.isFinal,
                  !(curStatus == .departed && newStatus == .taxiing) {
            // ("Departed" may only mean "left the gate": a source that says it is still taxiing is believed)
            new.status = cur.status
            new.departure.runway = new.departure.runway ?? cur.departure.runway
        } else if [.boarding, .gateClosed].contains(curStatus), [.scheduled, .delayed, .unknown, .checkIn].contains(newStatus),
                  new.departure.runway == nil, let dep = new.departure.best, Date() < dep.addingTimeInterval(45 * 60) {
            // boarding comes from the airport feed, which is not asked on every refresh: keep it until the plane moves
            new.status = cur.status
        } else if curStatus == .taxiing, [.scheduled, .delayed, .unknown, .checkIn, .boarding, .gateClosed].contains(newStatus),
                  let dep = new.departure.best, Date() < dep.addingTimeInterval(90 * 60) {
            // a plane that left the gate does not go back to boarding because the other source is behind
            new.status = cur.status
        } else if curStatus == .gateClosed, newStatus == .boarding {
            new.status = cur.status
        }

        // Delay notifications compare against the last time we told the user (catches creeping delays)
        let reference = cur.lastNotifiedDeparture ?? cur.departure.best
        new.lastNotifiedDeparture = reference
        if let r = reference, let n = new.departure.best, abs(n.timeIntervalSince(r)) >= 5 * 60 {
            new.lastNotifiedDeparture = n
        }

        let iso = ISO8601DateFormatter()
        DiagLog.add("refresh", "\(new.number) \(cur.status ?? "nil")→\(new.status ?? "nil") dep=\(new.departure.best.map(iso.string(from:)) ?? "–") arr=\(new.arrival.best.map(iso.string(from:)) ?? "–") gate=\(new.departure.gate ?? "–")\(new.gateConflict.map { " (andere Quelle: \($0))" } ?? "") belt=\(new.arrival.baggageBelt ?? "–") treffer=\(results.count)")
        let changes = Notifier.changes(old: cur, new: new)
        for c in changes { DiagLog.add("change", "\(c.title) | \(c.body)") }
        for change in changes {
            let title = change.title.replacingOccurrences(of: "\(new.number): ", with: "").replacingOccurrences(of: "\(new.number) ", with: "")
            new.log(title.prefix(1).uppercased() + String(title.dropFirst()) + " – " + change.body)
        }
        guard update(new) else { throw CocoaError(.fileWriteUnknown) }
        // with an own push server, the server sends these – don't notify twice. What only the phone can know
        // (a cancelled flight listed again) is said here in any case.
        if notify && Settings.notifyChanges {
            for change in changes where change.ownNotice || !PushClient.isConfigured {
                Notifier.post(id: "\(new.id)-\(change.title)", title: change.title, body: change.body)
            }
        }
        Notifier.scheduleReminders(for: new)
        HotelRoute.scheduleReminders(for: new, flights: flights)
        checkConnection(id, notify: notify)
    }

    /// Refresh interval depending on the flight phase:
    /// >24 h: 12 h · 24–4 h: 2 h · 4 h–75 min: 15 min · from 75 min before departure until takeoff: 5 min
    /// (also past the planned time, so delays show up right away) · in the air: 15 min, last 40 min 5 min
    /// · after landing every 10 min until the baggage belt is known (max. 1 h).
    static func refreshInterval(departure dep: Date, arrival arr: Date, now: Date, flight f: Flight) -> TimeInterval {
        let status = f.normalizedStatus
        if status == .canceled || status == .diverted { return 2 * 3600 }
        if status == .arrived || f.arrival.runway != nil {
            if now.timeIntervalSince(arr) > 3600 { return .infinity }
            if f.arrival.baggageBelt != nil, let last = f.lastUpdated, last > arr { return .infinity }
            return 10 * 60
        }
        if status == .taxiing { return 5 * 60 }      // rolling: takeoff is minutes away
        if f.isInAir || f.departure.runway != nil {
            return arr.timeIntervalSince(now) < 40 * 60 ? 5 * 60 : 15 * 60
        }
        let toDep = dep.timeIntervalSince(now)
        if toDep > 24 * 3600 { return 12 * 3600 }
        if toDep > 4 * 3600 { return 2 * 3600 }
        if toDep > 75 * 60 { return 15 * 60 }
        if toDep < -3 * 3600 { return 30 * 60 }
        return 5 * 60
    }

    /// Is this flight due for a refresh (phase interval, backoff after failures)?
    func isDue(_ f: Flight, force: Bool = false, now: Date = Date()) -> Bool {
        guard !f.isPast else { return false }
        let dep = f.departure.best ?? f.sortDate
        let arr = f.arrival.best ?? dep.addingTimeInterval(4 * 3600)
        // FlightAware alone only knows flights about 2 days ahead – don't pay for "not found". That is also the case
        // with both sources while AeroDataBox is out (quota used up): FlightAware was asked every hour for a flight
        // three days ahead and answered "not found" thirty times.
        let faAlone = FlightProvider.current == .flightaware || (FlightProvider.current == .both && !FlightData.adbAvailable)
        let horizon: TimeInterval = faAlone ? 46 * 3600 : 72 * 3600
        guard dep < now.addingTimeInterval(horizon), arr > now.addingTimeInterval(-90 * 60) else { return false }
        if let a = attempts[f.id] {
            let backoff = force || a.fails == 0 ? 60 : min(3600, 300 * pow(2, Double(a.fails - 1)))
            if now.timeIntervalSince(a.last) < backoff { return false }
        }
        let minAge: TimeInterval = force ? 60 : Self.refreshInterval(departure: dep, arrival: arr, now: now, flight: f)
        return f.lastUpdated.map { now.timeIntervalSince($0) > minAge } ?? true
    }

    private var quotaPaused: Bool {
        Date() < (UserDefaults.standard.object(forKey: "quotaPausedUntil") as? Date ?? .distantPast) || Date() < ratePausedUntil
    }

    /// Refreshes flights departing within the next 3 days or currently in the air. Only one run at a time.
    func refreshActive(force: Bool = false, notify: Bool = true) async {
        // Nothing to refresh while the file cannot be read yet – and a round over the empty list would end every
        // Live Activity and take the calendar entries out.
        reloadIfLocked()
        guard !locked else { return }
        guard force || Settings.autoRefresh else { return }
        if let running = refreshTask {
            await running.value
            return
        }
        let task = Task { await runRefresh(force: force, notify: notify) }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    private func runRefresh(force: Bool, notify: Bool) async {
        isRefreshing = true
        defer { isRefreshing = false }
        lastError = nil

        if FlightData.isConfigured && (force || !quotaPaused) {
            let now = Date()
            for f in flights.filter({ isDue($0, force: force, now: now) }) {
                do { try await refresh(f.id, notify: notify) } catch {
                    let brokenOff = (error as? URLError)?.code == .cancelled || error is CancellationError
                    if !brokenOff { lastError = error.localizedDescription }
                    DiagLog.add("refresh", "\(f.number) übersprungen: \(error.localizedDescription)")
                    if case APIError.rateLimited = error {
                        ratePausedUntil = Date().addingTimeInterval(120)   // per-minute limit: short pause
                        break
                    }
                    if case APIError.quota = error {
                        // Stop hammering the API when the monthly quota is used up
                        UserDefaults.standard.set(Date().addingTimeInterval(6 * 3600), forKey: "quotaPausedUntil")
                        lastError = String(localized: "API-Kontingent aufgebraucht – automatische Aktualisierung pausiert 6 h. Tipp: in den Einstellungen „Beide kombiniert“ oder FlightAware wählen.")
                        break
                    }
                }
            }
        }
        if force || !quotaPaused { await updateInbounds(force: force, notify: notify) }
        await updateLivePositions()
        await LiveFlight.syncAll(flights)
        LiveFlight.autoStartIfNeeded(upcoming)
        await CalendarSync.sync(flights, bookings: BookingStore.shared.bookings)
    }

    // MARK: Inbound aircraft

    /// Tracks the plane's previous leg: hourly from 8 h before departure, every 15 min in the last 3 h,
    /// and on past the planned time until we actually leave (that's when a late inbound matters most).
    func updateInbounds(force: Bool = false, notify: Bool = true) async {
        let now = Date()
        for f in flights {
            guard let dep = f.departure.best, dep > now.addingTimeInterval(-3 * 3600), dep < now.addingTimeInterval(8 * 3600),
                  f.departure.runway == nil, !f.normalizedStatus.isAirborne, !f.normalizedStatus.isFinal else { continue }
            if f.inbound?.landed == true { continue }
            let interval: TimeInterval = force ? 60 : dep.timeIntervalSince(now) > 3 * 3600 ? 3600 : 15 * 60
            let last = max(f.inbound?.updated ?? .distantPast, inboundAttempts[f.id] ?? .distantPast)
            if now.timeIntervalSince(last) < interval { continue }
            inboundAttempts[f.id] = now      // also counts when nothing is found
            await updateInbound(f.id, notify: notify)
        }
    }

    func updateInbound(_ id: UUID, notify: Bool = true) async {
        guard let f = flight(id) else { return }
        guard let new = try? await FlightData.inbound(for: f) else {
            DiagLog.add("inbound", "\(f.number) nichts gefunden (reg=\(f.aircraftReg ?? "–"), inboundID=\(f.inboundFAID == nil ? "nein" : "ja"))")
            // a leg kept from before that cannot be the one bringing our aircraft goes
            if var kept = flight(id), let old = kept.inbound,
               !old.brings(to: kept.departure.code, before: kept.departure.scheduled ?? kept.departure.best) {
                kept.inbound = nil
                update(kept)
            }
            return
        }
        DiagLog.add("inbound", "\(f.number) ← \(new.number) aus \(new.fromCode) gestartet=\(new.departed) gelandet=\(new.landed) an=\(new.arrival.map { ISO8601DateFormatter().string(from: $0) } ?? "–") verspätung=\(new.expectedDelay(ourDeparture: f.departure.best))")
        guard var current = flight(id) else { return }
        let old = current.inbound
        current.inbound = new
        if let legs = FlightData.lastLegs(for: id) { current.planeLegs = legs }
        if new.departed && old?.departed != true { current.log(String(localized: "Dein Flugzeug ist in \(new.fromCode) gestartet (\(new.number))")) }
        if new.landed && old?.landed != true { current.log(String(localized: "Dein Flugzeug ist aus \(new.fromCode) gelandet")) }
        guard update(current) else { return }
        Notifier.scheduleReminders(for: current)     // "boarding soon" waits for an aircraft that is still coming in
        guard notify, Settings.notifyChanges else { return }
        let ourDep = current.departure.best
        let delay = new.expectedDelay(ourDeparture: ourDep)
        let oldDelay = old?.expectedDelay(ourDeparture: ourDep) ?? 0
        let tag = "\(id)-inbound"
        if new.isCanceled && old?.isCanceled != true {
            Notifier.post(id: "\(tag)-cancel", title: String(localized: "\(current.number): Zubringer annulliert"),
                          body: String(localized: "Der Flug \(new.number), der dein Flugzeug bringen sollte, ist annulliert. Mögliche Verspätung oder Flugzeugwechsel."))
        } else if delay >= 15 && delay >= oldDelay + 15 {
            Notifier.post(id: "\(tag)-delay-\(delay)", title: String(localized: "\(current.number): Flugzeug kommt spät"),
                          body: String(localized: "Dein Flugzeug (\(new.number) aus \(new.fromCode)) landet erst \(Fmt.time(new.arrival, current.departure.tz)). Abflug wohl ca. \(delay) Min. später."))
        } else if new.departed && old?.departed == false {
            Notifier.post(id: "\(tag)-dep", title: String(localized: "\(current.number): Flugzeug ist unterwegs"),
                          body: String(localized: "Dein Flugzeug ist als \(new.number) in \(new.fromCode) gestartet. Landung ca. \(Fmt.time(new.arrival, current.departure.tz))."))
        } else if new.landed && old?.landed == false {
            Notifier.post(id: "\(tag)-land", title: String(localized: "\(current.number): Flugzeug ist da"),
                          body: String(localized: "Dein Flugzeug ist aus \(new.fromCode) gelandet."))
        }
    }

    /// Live data: free ADS-B first (departure/landing detection, position, ETA), then OpenSky / FlightAware as fallback.
    func updateLive(_ id: UUID) async {
        // several triggers can ask at the same moment – one lookup per flight at a time is enough
        guard let f = flight(id), isLiveWindow(f), !liveBusy.contains(id) else { return }
        liveBusy.insert(id)
        defer { liveBusy.remove(id) }
        if let cs = LiveADSB.callsign(for: f) {
            let asked = Date()
            var fix = await LiveADSB.lookup(callsign: cs)
            var via = "cs=\(cs)"
            // The aircraft itself (transponder code, then registration). While it may still be flying the previous leg,
            // only a position on the ground counts.
            let previousLegOver = f.inbound?.landed == true || (f.inbound == nil && (f.departure.best.map { Date() > $0 } ?? false))
            if fix == nil, let hex = f.icao24, !hex.isEmpty {
                via += " hex=\(hex)"
                if let byHex = await LiveADSB.lookup(hex: hex), byHex.onGround || previousLegOver { fix = byHex }
            }
            if fix == nil, let reg = f.aircraftReg, !reg.isEmpty {
                via += " reg=\(reg)"
                if let byReg = await LiveADSB.lookup(registration: reg), byReg.onGround || previousLegOver { fix = byReg }
            }
            guard var current = flight(id) else { return }
            // "no aircraft found" and "nobody answered" are two different things when something has to be looked into
            let nothing = LiveADSB.lastAnswer(for: cs) >= asked ? "kein Treffer" : "keine Antwort vom Positionsdienst"
            DiagLog.add("adsb", "\(f.number) \(via) " + (fix.map { String(format: "%.3f/%.3f %@ boden=%@", $0.position.lat, $0.position.lon, $0.position.source, $0.onGround ? "ja" : "nein") } ?? nothing))
            let notes = LiveADSB.apply(fix, to: &current, asked: asked)
            if fix != nil || !notes.isEmpty {
                for n in notes { current.log(n.takeoff ? String(localized: "Gestartet (Live-Position)") : String(localized: "Gelandet (Live-Position)")) }
                guard update(current) else { return }
                if Settings.notifyChanges && !PushClient.isConfigured {
                    for n in notes { Notifier.post(id: "\(id)-\(n.title)", title: n.title, body: n.body) }
                }
                if fix != nil { return }
            }
        }
        // re-read: ADS-B may just have marked the flight as landed
        guard let now = flight(id), now.isInAir else { return }
        var pos: LivePosition?
        if let hex = now.icao24, !hex.isEmpty {
            pos = try? await OpenSky.position(icao24: hex)
        }
        // paid fallback: at most every 15 min
        if pos == nil, let faID = now.faFlightID, FlightAware.hasKey, !quotaPaused,
           Date().timeIntervalSince(positionQueries[id] ?? .distantPast) > 15 * 60 {
            positionQueries[id] = Date()
            pos = try? await FlightAware.position(faID)
        }
        if let pos { DiagLog.add("position", "\(now.number) \(pos.source) " + String(format: "%.3f/%.3f", pos.lat, pos.lon) + " alt=\(pos.altitudeM.map { String(format: "%.0f", $0) } ?? "–")m plausibel=\(now.isPlausible(pos))") }
        guard let pos, var current = flight(id), current.isPlausible(pos) || Flight.hasNoCoordinates(pos) else { return }
        // The free networks often lose an aircraft on its last metres, and the flight sources report a landing minutes
        // late. OpenSky then has it standing at the destination already: that is a landing like one seen above.
        if pos.onGround, current.isPlausible(pos) {
            var landed = current
            let notes = LiveADSB.apply(LiveADSB.Fix(position: pos, onGround: true), to: &landed)
            if !notes.isEmpty {
                for n in notes { landed.log(n.takeoff ? String(localized: "Gestartet (Live-Position)") : String(localized: "Gelandet (Live-Position)")) }
                guard update(landed) else { return }
                if Settings.notifyChanges && !PushClient.isConfigured {
                    for n in notes { Notifier.post(id: "\(id)-\(n.title)", title: n.title, body: n.body) }
                }
                return
            }
        }
        if let old = current.lastPosition, old.timestamp >= pos.timestamp { return }
        current.lastPosition = pos
        update(current)
    }

    /// From 45 min before departure until 3 h after the expected arrival (unless landed/cancelled).
    private func isLiveWindow(_ f: Flight, now: Date = Date()) -> Bool {
        guard !f.normalizedStatus.isFinal || (f.normalizedStatus == .arrived && f.arrival.runway == nil),
              let dep = f.departure.best else { return f.isInAir }
        let arr = f.arrival.best ?? dep.addingTimeInterval(12 * 3600)
        return now > dep.addingTimeInterval(-45 * 60) && now < arr.addingTimeInterval(3 * 3600)
    }

    func updateLivePositions() async {
        for f in flights where isLiveWindow(f) { await updateLive(f.id) }
    }

    // MARK: Persistence

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    @ObservationIgnored private var writable = true
    /// The file is there but could not be read yet (phone not unlocked since it was switched on)
    @ObservationIgnored private(set) var locked = false

    private func load() {
        let loaded = SafeFile.load([Flight].self, from: fileURL, decoder: Self.decoder)
        writable = loaded.writable
        let suggestions = SafeFile.load([Flight].self, from: pendingURL, decoder: Self.decoder)
        pending = suggestions.value ?? []
        pendingWritable = suggestions.writable
        locked = loaded.locked || suggestions.locked
        flights = (loaded.value ?? []).map(Self.tidied)
    }

    /// Reads the file again once that is possible (see StoreLock).
    func reloadIfLocked() {
        guard locked else { return }
        load()
        guard !locked else { return }
        fillAirports()
        LiveFlight.publish(upcoming)
        PushClient.scheduleSync()
    }

    private func write(_ entries: [Flight], to url: URL, allowed: Bool) -> Bool {
        do {
            guard allowed else { throw CocoaError(.fileWriteNoPermission) }
            try Self.encoder.encode(entries).write(to: url, options: .atomic)
            return true
        } catch {
            PersistenceFailure.report()
            return false
        }
    }

    @discardableResult
    private func save(_ next: [Flight]) -> Bool {
        guard write(next, to: fileURL, allowed: writable) else { return false }
        flights = next
        LiveFlight.publish(upcoming)
        PushClient.scheduleSync()
        return true
    }

    /// The share format has its own allowlist, including at the airport level. Keep empty strings for the
    /// two required keys of the original Flight decoder. Never include user text, links or change history.
    private struct SharedFlightRecord: Encodable {
        struct Endpoint: Encodable {
            let iata: String?, icao: String?, countryCode: String?, timeZone: String?
            let lat: Double?, lon: Double?
            let scheduled: Date?, revised: Date?, predicted: Date?, runway: Date?

            init(_ e: FlightEndpoint) {
                iata = Self.code(e.iata, length: 3)
                icao = Self.code(e.icao, length: 4)
                countryCode = Self.code(e.countryCode, length: 2)
                timeZone = e.timeZone.flatMap { TimeZone(identifier: $0)?.identifier }
                lat = e.coordinate?.latitude
                lon = e.coordinate?.longitude
                scheduled = e.scheduled
                revised = e.revised
                predicted = e.predicted
                runway = e.runway
            }

            private static func code(_ value: String?, length: Int) -> String? {
                guard let value, value.count == length,
                      value.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
                return value
            }
        }

        let id: UUID
        let number: String, date: String, status: String
        let departure: Endpoint, arrival: Endpoint
        let distanceKm: Double?
        let notes = ""
        let seat = ""

        init(_ f: Flight) {
            id = f.id
            number = f.number.range(of: #"^[A-Za-z0-9]{2,3} ?[0-9]{1,4}[A-Za-z]?\z"#, options: .regularExpression) != nil ? f.number : "?"
            date = f.date.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}\z"#, options: .regularExpression) != nil ? f.date : ""
            status = f.normalizedStatus.rawValue
            departure = Endpoint(f.departure)
            arrival = Endpoint(f.arrival)
            distanceKm = f.computedDistanceKm
        }
    }

    func exportURL() -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(path: "Awaymate-Fluege.json")
        do {
            try Self.encoder.encode(flights.map(SharedFlightRecord.init)).write(to: url, options: .atomic)
            return url
        } catch {
            PersistenceFailure.report()
            return nil
        }
    }

    @discardableResult
    func importFlights(from url: URL) throws -> Int {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let imported = try Self.decoder.decode([Flight].self, from: data)
        var next = flights
        var importedFlights: [Flight] = []
        for f in imported where !next.contains(where: { $0.id == f.id || Self.isSameFlight($0, f) }) {
            // a public link belongs to the phone that made it: a file from outside must not bring one along
            var own = Self.tidied(f)
            own.shareToken = nil
            // Deleted here before: for the other devices that id stays deleted for good, and the next sync would take
            // the flight away again. A flight brought back on purpose is a new entry.
            if DeviceSync.deleted[own.id.uuidString] != nil { own.id = UUID() }
            own.modified = Date()
            next.append(own)
            importedFlights.append(own)
        }
        guard !importedFlights.isEmpty else { return 0 }
        guard save(next) else { throw CocoaError(.fileWriteUnknown) }
        added(importedFlights)
        return importedFlights.count
    }
}
