import Foundation
import WidgetKit
import CoreLocation
import Observation
import CryptoKit

struct PackItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var done = false
    /// Raw value of a `PackCategory` (nil in lists from older versions)
    var category: String? = nil
    /// Why it is on the list (from the AI)
    var note: String? = nil
    /// Needed once per day of the trip – shown with the number of days
    var perDay: Bool? = nil
    /// From the traveller's own profile
    var personal: Bool? = nil

    var group: PackCategory { category.flatMap(PackCategory.init(rawValue:)) ?? PackCategory.guess(name) }
}

enum PackCategory: String, CaseIterable, Identifiable {
    case documents, health, tech, clothes, hygiene, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .documents: String(localized: "Dokumente & Geld")
        case .health: String(localized: "Gesundheit")
        case .tech: String(localized: "Technik")
        case .clothes: String(localized: "Kleidung")
        case .hygiene: String(localized: "Hygiene")
        case .other: String(localized: "Sonstiges")
        }
    }

    var icon: String {
        switch self {
        case .documents: "doc.text"
        case .health: "cross.case"
        case .tech: "bolt"
        case .clothes: "tshirt"
        case .hygiene: "drop"
        case .other: "shippingbox"
        }
    }

    /// The standard items with their category.
    static var defaults: [(String, PackCategory)] {
        [(String(localized: "Pass / ID"), .documents), (String(localized: "Kreditkarte & etwas Bargeld"), .documents),
         (String(localized: "Reiseversicherung"), .documents), (String(localized: "Online eingecheckt"), .documents),
         (String(localized: "Medikamente"), .health),
         (String(localized: "Handy-Ladekabel"), .tech), (String(localized: "Powerbank"), .tech), (String(localized: "Kopfhörer"), .tech),
         (String(localized: "Reiseadapter"), .tech), (String(localized: "eSIM / Roaming geprüft"), .tech),
         (String(localized: "Kleider"), .clothes), (String(localized: "Zahnbürste & Kulturbeutel"), .hygiene)]
    }

    /// For items from older versions that carry no category.
    static func guess(_ name: String) -> PackCategory {
        defaults.first { $0.0 == name }?.1 ?? .other
    }
}

/// Day-by-day plan of a trip. An assistant writes it through the connector; on the phone its items are ticked off,
/// moved between days and pulled into "today". An item with a place found on the map gets ride and route buttons.
struct TripPlan: Codable, Hashable {
    struct Item: Codable, Hashable {
        var time: String
        var title: String
        var description: String
        var kind: String
        /// Address as the assistant or the traveller gave it (helps to find the place)
        var address: String? = nil
        /// Where the map found the place, and how the map calls it. Never taken from an assistant.
        var lat: Double? = nil
        var lon: Double? = nil
        var found: String? = nil
        /// The map was asked and knew no such place. (An earlier field for this also recorded lookups that merely
        /// failed, so it is no longer read.)
        var missing: Bool? = nil
        /// The traveller chose the place from a search (it is kept whatever kind the item has)
        var picked: Bool? = nil
        var done: Bool? = nil

        /// A plan also holds things to do and reminders. Only what names a place is looked up on the map: an item
        /// with an address, or a sight, a meal, a shop or a night out.
        var isPlace: Bool {
            !(address ?? "").isEmpty || ["sight", "food", "nightlife", "shopping"].contains(kind)
        }

        var isDone: Bool { done == true }
        var coordinate: CLLocationCoordinate2D? {
            guard let lat, let lon else { return nil }
            let point = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            return CLLocationCoordinate2DIsValid(point) ? point : nil
        }
    }
    struct Day: Codable, Hashable {
        var date: String
        var title: String
        var items: [Item]
    }
    var summary: String
    var days: [Day]
    var tips: [String]
    var packing: [String]
    var budget: String

    static let empty = TripPlan(summary: "", days: [], tips: [], packing: [], budget: "")

    /// The model sometimes returns an empty skeleton – don't save that.
    var isUsable: Bool { !days.isEmpty && days.contains { !$0.items.isEmpty } }

    static func dayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// Index of the day with this date; the day is created (in date order) if the plan has none.
    mutating func day(_ key: String) -> Int {
        if let i = days.firstIndex(where: { $0.date == key }) { return i }
        let at = days.firstIndex(where: { $0.date > key }) ?? days.count
        days.insert(Day(date: key, title: "", items: []), at: at)
        return at
    }

    /// Moves an item to another day. Days left empty by a move disappear, unless an assistant gave them a title.
    mutating func move(day: Int, item: Int, to key: String) {
        guard days.indices.contains(day), days[day].items.indices.contains(item), days[day].date != key else { return }
        let moved = days[day].items.remove(at: item)
        let from = days[day].date
        let target = self.day(key)
        days[target].items.append(moved)
        days.removeAll { $0.date == from && $0.items.isEmpty && $0.title.isEmpty }
    }
}

struct Trip: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// First and last day: calendar days, stored as noon UTC of the date (see TripDay). Read them through
    /// `firstDay` / `lastDay` or `startDay` / `endDay`, never as moments.
    var start: Date
    var end: Date
    var notes = ""
    var packing: [PackItem] = Trip.defaultPacking()
    var plan: TripPlan? = nil
    /// Last change on any device (for the sync between devices)
    var modified: Date? = nil
    /// Random id of the public trip page on the user's own server (nil = not shared)
    var shareToken: String? = nil
    /// What to take care of at home before leaving (nil = not created yet)
    var prep: [PackItem]? = nil

    /// Calendar days of the trip, first and last day included (for counting medication, clothes …).
    var days: Int { max(1, lastDay - firstDay + 1) }
    var nights: Int { days - 1 }

    /// First and last day as numbers (days since 1970): the same in every time zone.
    var firstDay: Int { TripDay.index(start) }
    var lastDay: Int { max(TripDay.index(start), TripDay.index(end)) }
    /// Start of the first and of the last day in the phone's time zone (for display, date pickers, reminders).
    var startDay: Date { TripDay.local(firstDay) }
    var endDay: Date { TripDay.local(lastDay) }
    /// Its last day is over.
    var isOver: Bool { lastDay < TripDay.today }
    /// Today is one of its days.
    var isOn: Bool { firstDay <= TripDay.today && TripDay.today <= lastDay }

    /// Only ordinary entries participate in trip sync. The profile has its own consent switch.
    var forSync: Trip {
        var t = self
        t.packing.removeAll { $0.personal == true }
        t.prep?.removeAll { $0.personal == true }
        return t
    }

    /// A remote edit can replace the ordinary lists but never the personal checks and notes on this phone.
    /// Only seed a newly received trip. An empty list on an existing trip may be a deliberate removal.
    func withLocalItems(from local: Trip?, essentials: @autoclosure () -> [PackItem]) -> Trip {
        var t = forSync
        func restore(_ items: [PackItem], into list: [PackItem]) -> [PackItem] {
            let ids = Set(items.map(\.id))
            return list.filter { !ids.contains($0.id) } + items
        }
        if let local {
            t.packing = restore(local.packing.filter { $0.personal == true }, into: t.packing)
            let prepItems = local.prep?.filter { $0.personal == true } ?? []
            if !prepItems.isEmpty { t.prep = restore(prepItems, into: t.prep ?? []) }
        } else if !isOver {
            let names = Set(t.packing.map { $0.name.lowercased() })
            t.packing += essentials().filter { !names.contains($0.name.lowercased()) }
        }
        return t
    }

    /// The standard list plus the things from the traveller's own profile.
    static func defaultPacking() -> [PackItem] {
        let base = PackCategory.defaults.map { PackItem(name: $0.0, category: $0.1.rawValue) }
        let names = Set(base.map { $0.name.lowercased() })
        return base + TravelProfile.packItems.filter { !names.contains($0.name.lowercased()) }
    }
}

@MainActor
@Observable
final class TripStore {
    static let shared = TripStore()
    private(set) var trips: [Trip] = []
    private let file: URL

    init(file: URL = URL.documentsDirectory.appending(path: "trips.json")) {
        self.file = file
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let loaded = SafeFile.load([Trip].self, from: file, decoder: d)
        writable = loaded.writable
        locked = loaded.locked
        trips = loaded.value ?? []
    }

    @ObservationIgnored private var writable = true
    /// The file is there but could not be read yet (phone not unlocked since it was switched on)
    @ObservationIgnored private(set) var locked = false

    /// Reads the file again once that is possible (see StoreLock).
    func reloadIfLocked() {
        guard locked else { return }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let loaded = SafeFile.load([Trip].self, from: file, decoder: d)
        guard !loaded.locked else { return }
        writable = loaded.writable
        locked = false
        trips = loaded.value ?? []
        shareWithWidget()
    }

    private func save(_ next: [Trip]) -> Bool {
        guard writable else { PersistenceFailure.report(); return false }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        do {
            try e.encode(next).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            PersistenceFailure.report()
            return false
        }
        trips = next
        TripReminders.schedule(trips)
        shareWithWidget()
        return true
    }

    /// The trips still ahead (or under way) for the countdown widget: only name, days and the number of flights.
    func shareWithWidget() {
        guard !locked else { return }
        let list = trips.filter { !$0.isOver }
            .sorted { $0.firstDay < $1.firstDay }.prefix(5)
            .map { WidgetTrip(name: $0.name, start: TripDay.stored($0.firstDay), end: TripDay.stored($0.lastDay),
                              flights: flights(for: $0, in: FlightStore.shared).count) }
        let next = Array(list)
        guard next != SharedStore.readTrips() else { return }
        SharedStore.writeTrips(next)
        WidgetCenter.shared.reloadTimelines(ofKind: "TripCountdown")
    }

    /// Turns flights that belong together into trips by themselves. A trip the user deleted is not created again;
    /// it stays a suggestion.
    func createFromFlights(_ store: FlightStore) {
        settleDays(store)
        var known = UserDefaults.standard.stringArray(forKey: "autoTrips") ?? []
        let home = HotelRoute.homeAirport
        let gone = DeviceSync.deleted
        let covered = Set(trips.flatMap { flights(for: $0, in: store).map(\.id) })
        for group in flightGroups(from: store) {
            let t = group.trip
            // The return flight often arrives later than the outbound one (another mail, another day): it belongs to the
            // trip that is still open – one that has not come back to where it started – instead of starting a second one.
            // Only when the new flights really carry on from where that trip stands: they start at the airport
            // its last flight landed at. A one-way trip does not swallow the next, unrelated one.
            let next = store.flights.filter { abs($0.sortDate.timeIntervalSince(group.from)) < 60 }.min { $0.sortDate < $1.sortDate }
            if let next, let open = trips.first(where: { trip in
                // (counted in days: the new flights begin after the trip's first day and at most three weeks after its last)
                let gap = t.firstDay - trip.lastDay
                guard t.firstDay >= trip.firstDay, gap >= -1, gap <= 21 else { return false }
                let legs = flights(for: trip, in: store)
                guard let first = legs.first, let last = legs.last else { return false }
                return last.arrival.code != first.departure.code && (home.isEmpty || last.arrival.code != home)
                    && next.departure.code == last.arrival.code
            }) {
                var trip = open
                if t.lastDay > trip.lastDay { trip.end = TripDay.stored(t.lastDay) }
                // The checklist was made for the trip as it was. What the longer trip needs in addition comes in –
                // and nothing the traveller removed from the list comes back.
                if trip.lastDay != open.lastDay, let prep = trip.prep {
                    let wasAbroad = flights(for: open, in: store).contains { AirportBuffer.isInternational($0) }
                    let abroad = flights(for: trip, in: store).contains { AirportBuffer.isInternational($0) }
                    let had = Set(TripPrep.items(days: open.days, abroad: wasAbroad).map(\.name))
                    let names = Set(prep.map(\.name))
                    let more = TripPrep.items(days: trip.days, abroad: abroad).filter { !had.contains($0.name) && !names.contains($0.name) }
                    trip.prep = prep + more
                }
                upsert(trip)
                continue
            }
            // A trip the traveller deleted does not come back from its flights: only a flight that was not part of
            // it makes a new trip. (The suggestion's own flights: the free ones between its first and its last.)
            // Its flights may still join a trip that is open, above – that is not the deleted trip coming back.
            let own = store.flights.filter { !covered.contains($0.id) && $0.sortDate >= group.from.addingTimeInterval(-60) && $0.sortDate <= group.to }
            if !own.isEmpty, own.allSatisfy({ gone[Self.declinedMark($0.id).uuidString] != nil }) { continue }
            // (named by the moment of the first departure, as every build did: the same trip on every device)
            let key = String(Int(group.from.timeIntervalSince1970 / 3600))
            guard !known.contains(key) else { continue }
            var trip = t
            // the same flights give the same trip on every device, so two devices cannot create it twice
            trip.id = Self.autoID(key)
            guard !trips.contains(where: { $0.id == trip.id }) else { continue }
            trip.prep = TripPrep.items(days: trip.days, abroad: flights(for: trip, in: store).contains { AirportBuffer.isInternational($0) })
            guard upsert(trip) else { return }
            known.append(key)
            UserDefaults.standard.set(Array(known.suffix(200)), forKey: "autoTrips")
        }
    }

    /// Mark for "a trip with this flight was deleted", remembered like a deletion (and carried to the other devices
    /// with them): an id made from the flight's own id, which stays the same when the airline moves the times.
    private static func declinedMark(_ flight: UUID) -> UUID { autoID("deleted-with-flight-" + flight.uuidString) }

    private static func autoID(_ key: String) -> UUID {
        let hash = Array(SHA256.hash(data: Data(("awaymate-trip-" + key).utf8)))
        return UUID(uuid: (hash[0], hash[1], hash[2], hash[3], hash[4], hash[5], hash[6], hash[7],
                           hash[8], hash[9], hash[10], hash[11], hash[12], hash[13], hash[14], hash[15]))
    }

    /// New things from the travel profile go onto the packing lists of all trips that are still ahead.
    func addEssentials(_ items: [PackItem]) -> Bool {
        var next = trips
        for i in next.indices where !next[i].isOver {
            let existing = Set(next[i].packing.map { $0.name.lowercased() })
            next[i].packing += items.filter { !existing.contains($0.name.lowercased()) }
        }
        return next == trips || save(next)
    }

    /// `touch: false` for changes the app makes by itself (e.g. creating the checklist for home): they must not
    /// look newer than what the user changed on another device.
    @discardableResult
    func upsert(_ trip: Trip, touch: Bool = true) -> Bool {
        var t = settled(trip, FlightStore.shared.flights)
        var next = trips
        let index = next.firstIndex(where: { $0.id == t.id })
        // Ticking a personal item must not win over a concurrent edit of the public trip.
        let localOnly = index.map { next[$0].forSync == t.forSync } ?? false
        if touch && !localOnly { t.modified = Date() }
        if let index { next[index] = t } else { next.append(t) }
        guard save(next.sorted { $0.start > $1.start }) else { return false }
        if !localOnly {
            DeviceSync.scheduleSync()
            if t.shareToken != nil { PushClient.scheduleSync() }
        }
        return true
    }

    func delete(_ ids: [UUID]) {
        let removed = trips.filter { ids.contains($0.id) }
        guard save(trips.filter { !ids.contains($0.id) }) else { return }
        // Only revoke and mark a deletion once it is safely on disk.
        for t in removed { PushClient.revokeShare(t.shareToken) }
        let marks = removed.flatMap { flights(for: $0, in: FlightStore.shared) }.map { Self.declinedMark($0.id) }
        DeviceSync.noteDeleted(ids + marks)
    }

    /// Result of a sync with the other devices.
    @discardableResult
    func replaceAll(_ merged: [Trip]) -> Bool {
        let flights = FlightStore.shared.flights
        let fixed = merged.map { settled($0, flights) }
        let sorted = fixed.sorted { $0.start > $1.start }
        guard sorted == trips || save(sorted) else { return false }
        if fixed != merged { DeviceSync.scheduleSync() }
        return true
    }

    /// Trips stored the old way (as moments) become days once.
    func settleDays(_ store: FlightStore) {
        guard writable, !store.locked else { return }
        let first = !UserDefaults.standard.bool(forKey: "tripDaysSettled")
        let fixed = trips.map { settled($0, store.flights, first: first) }
        if fixed != trips {
            guard save(fixed.sorted { $0.start > $1.start }) else { return }
            DeviceSync.scheduleSync()
        }
        if first { UserDefaults.standard.set(true, forKey: "tripDaysSettled") }
    }

    /// A trip with its first and last day in the form of days (see TripDay). One that an earlier build stored as
    /// moments is worked out once: a moment that is a flight's departure or arrival means the day at that airport;
    /// any other one the day it falls on in the phone's time zone right now – the day the traveller has been seeing.
    private func settled(_ trip: Trip, _ flights: [Flight], first pass: Bool = false) -> Trip {
        guard !Self.isDay(trip.start, first: pass) || !Self.isDay(trip.end, first: pass) else { return trip }
        var first = Self.day(trip.start, arriving: false, flights, first: pass)
        var last = Self.day(trip.end, arriving: true, flights, first: pass)
        // No flight leaves the trip by this: what the old way of counting (the phone's own days) took as part of it
        // stays part of it.
        let cal = Calendar.current
        let from = cal.startOfDay(for: trip.start)
        let to = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: trip.end)) ?? trip.end
        for f in flights where f.sortDate >= from && f.sortDate < to {
            first = min(first, f.departureDay)
            last = max(last, f.departureDay)
        }
        var t = trip
        t.start = TripDay.stored(first)
        t.end = TripDay.stored(max(first, last))
        return t
    }

    /// Is this stored value a day? The very first time this build looks at a phone's trips there is one case where
    /// noon UTC is none: on a phone twelve hours ahead of UTC (New Zealand in winter, Fiji) it is the phone's own
    /// midnight, which is how the earlier build wrote the days of the camper log. (The server never writes noon
    /// for a phone that far east.) Taken for a day it would be the day before.
    private static func isDay(_ d: Date, first: Bool) -> Bool {
        TripDay.isDay(d) && !(first && TimeZone.current.secondsFromGMT(for: d) == 43200)
    }

    private static func day(_ moment: Date, arriving: Bool, _ flights: [Flight], first: Bool) -> Int {
        guard !isDay(moment, first: first) else { return TripDay.index(moment) }
        for f in flights {
            let place = arriving ? f.arrival : f.departure
            var times: [Date?] = [place.scheduled, place.revised, place.predicted, place.runway]
            if !arriving { times.append(f.sortDate) }
            let hit = times.contains { time in
                guard let time else { return false }
                return abs(time.timeIntervalSince(moment)) < 60
            }
            if hit { return TripDay.index(moment, in: place.tz) }
        }
        // (noon UTC that is no day is the phone's own midnight, see isDay)
        return TripDay.isDay(moment) ? TripDay.index(moment, in: .current) : TripDay.index(moment)
    }

    /// The flights of a trip: those that depart on one of its days – the day at the departure airport, so the answer
    /// is the same wherever the phone is.
    func flights(for trip: Trip, in store: FlightStore) -> [Flight] {
        let first = trip.firstDay, last = trip.lastDay
        let lower = Double(first) * 86400, upper = Double(last + 1) * 86400
        return store.flights.filter { f in
            // (time zones lie between 12 hours behind UTC and 14 ahead: most flights are clearly in or out, and
            // only one near the first or the last day needs its airport's own day)
            let s = f.sortDate.timeIntervalSince1970
            guard s >= lower - 14 * 3600, s < upper + 12 * 3600 else { return false }
            if s >= lower + 12 * 3600, s < upper - 14 * 3600 { return true }
            let day = f.departureDay
            return day >= first && day <= last
        }
        .sorted { $0.sortDate < $1.sortDate }
    }

    /// Suggests trips from flights that are not yet part of a trip (flights within 21 days of each other).
    func suggestions(from store: FlightStore) -> [Trip] {
        flightGroups(from: store).map { $0.trip }
    }

    /// The suggestions, each with the moments its flights begin and end at.
    private func flightGroups(from store: FlightStore) -> [(trip: Trip, from: Date, to: Date)] {
        let covered = Set(trips.flatMap { flights(for: $0, in: store).map(\.id) })
        let free = store.flights.filter { !covered.contains($0.id) }.sorted { $0.sortDate < $1.sortDate }
        let home = HotelRoute.homeAirport
        var groups: [[Flight]] = []
        var closed = true
        for f in free {
            if !closed, let last = groups.last?.last, f.sortDate.timeIntervalSince(last.sortDate) < 21 * 86400 {
                groups[groups.count - 1].append(f)
            } else {
                groups.append([f])
            }
            // back home (or back where the trip started): the trip is complete, the next flight starts a new one
            let origin = groups[groups.count - 1][0].departure.code
            closed = f.arrival.code == origin || (!home.isEmpty && f.arrival.code == home)
        }
        return groups.map { g -> (trip: Trip, from: Date, to: Date) in
            // name: where you stayed longest (largest gap between landing and the next departure), not just the middle flight
            var best = g[0].arrival.displayCity
            var longest: TimeInterval = -1
            for (i, f) in g.enumerated() where i + 1 < g.count {
                let stay = g[i + 1].sortDate.timeIntervalSince(f.arrival.best ?? f.sortDate)
                if stay > longest && f.arrival.code != g[0].departure.code { longest = stay; best = f.arrival.displayCity }
            }
            let from = g[0].sortDate, ending = g[g.count - 1]
            let to = ending.arrival.best ?? ending.sortDate
            // The trip's days are those at the airports: from the day of the first departure there to the day of the
            // last arrival there – and no flight of the group outside them, whatever the date line does.
            let days = g.map { $0.departureDay }
            let first = days.min() ?? TripDay.index(from)
            var last = days.max() ?? first
            if let landed = ending.arrival.best { last = max(last, TripDay.index(landed, in: ending.arrival.tz)) }
            return (trip: Trip(name: best, start: TripDay.stored(first), end: TripDay.stored(last)), from: from, to: to)
        }
        // only trips that are still ahead or running – past flights need no suggestion
        .filter { $0.to >= Date() }
    }
}

extension Flight {
    /// The calendar day it departs on, at the departure airport (days since 1970, see TripDay).
    var departureDay: Int { TripDay.index(sortDate, in: departure.tz) }
}

/// Files (boarding passes, bookings, …) stored per flight.
enum FlightDocs {
    static func folder(_ id: UUID) -> URL {
        let url = URL.documentsDirectory.appending(path: "docs/\(id.uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func list(_ id: UUID) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder(id), includingPropertiesForKeys: nil))?
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
    }

    @discardableResult
    static func add(_ source: URL, to id: UUID) -> Bool {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        var target = folder(id).appending(path: source.lastPathComponent)
        // the path as it is on disk: the default form writes a space as "%20", and a name with a space or an umlaut
        // was never found
        if FileManager.default.fileExists(atPath: target.path(percentEncoded: false)) {
            target = folder(id).appending(path: "\(Int(Date().timeIntervalSince1970))-\(source.lastPathComponent)")
        }
        do {
            try FileManager.default.copyItem(at: source, to: target)
            return true
        } catch {
            PersistenceFailure.report()
            return false
        }
    }

    static func addImage(_ data: Data, to id: UUID) {
        let target = folder(id).appending(path: "Foto-\(UUID().uuidString).jpg")
        do { try data.write(to: target, options: .atomic) } catch { PersistenceFailure.report() }
    }

    static func delete(_ url: URL) {
        do { try FileManager.default.removeItem(at: url) }
        catch { PersistenceFailure.report() }
    }

    private static func place(_ id: UUID) -> URL { URL.documentsDirectory.appending(path: "docs/\(id.uuidString)") }

    /// Everything kept for a flight that no longer exists. Left behind, the files stayed in the app's storage and in
    /// every backup of the phone, with no page left that shows them.
    static func removeAll(for id: UUID) { try? FileManager.default.removeItem(at: place(id)) }

    /// One entry was folded into another or replaced by it: its documents go along to the entry that stays.
    static func move(from old: UUID, to kept: UUID) {
        guard old != kept else { return }
        guard FileManager.default.fileExists(atPath: place(old).path(percentEncoded: false)) else { return }
        guard let files = try? FileManager.default.contentsOfDirectory(at: place(old), includingPropertiesForKeys: nil) else {
            PersistenceFailure.report()
            return
        }
        var left = false
        for file in files {
            // a name that is free at the new place: counted up until nothing is in the way
            let name = file.lastPathComponent
            var target = folder(kept).appending(path: name)
            var n = 2
            while FileManager.default.fileExists(atPath: target.path(percentEncoded: false)), n < 500 {
                target = folder(kept).appending(path: "\(n)-\(name)")
                n += 1
            }
            if (try? FileManager.default.moveItem(at: file, to: target)) == nil { left = true }
        }
        // a file that could not be moved stays where it is rather than being deleted along with the folder
        if left { PersistenceFailure.report() }
        else if (try? FileManager.default.contentsOfDirectory(atPath: place(old).path(percentEncoded: false)))?.isEmpty == true {
            removeAll(for: old)
        }
    }
}
