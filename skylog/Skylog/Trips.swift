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
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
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
    var days: Int {
        let cal = Calendar.current
        return max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 0) + 1)
    }
    var nights: Int { days - 1 }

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
    private let file = URL.documentsDirectory.appending(path: "trips.json")

    init() {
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

    private func save() {
        guard writable else { return }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        try? e.encode(trips).write(to: file, options: .atomic)
        TripReminders.schedule(trips)
        shareWithWidget()
    }

    /// The trips still ahead (or under way) for the countdown widget: only name, days and the number of flights.
    func shareWithWidget() {
        guard !locked else { return }
        let today = Calendar.current.startOfDay(for: Date())
        let list = trips.filter { Calendar.current.startOfDay(for: $0.end) >= today }
            .sorted { $0.start < $1.start }.prefix(5)
            .map { WidgetTrip(name: $0.name, start: $0.start, end: $0.end, flights: flights(for: $0, in: FlightStore.shared).count) }
        let next = Array(list)
        guard next != SharedStore.readTrips() else { return }
        SharedStore.writeTrips(next)
        WidgetCenter.shared.reloadTimelines(ofKind: "TripCountdown")
    }

    /// Turns flights that belong together into trips by themselves. A trip the user deleted is not created again;
    /// it stays a suggestion.
    func createFromFlights(_ store: FlightStore) {
        var known = UserDefaults.standard.stringArray(forKey: "autoTrips") ?? []
        let home = HotelRoute.homeAirport
        let gone = DeviceSync.deleted
        let covered = Set(trips.flatMap { flights(for: $0, in: store).map(\.id) })
        for t in suggestions(from: store) {
            // The return flight often arrives later than the outbound one (another mail, another day): it belongs to the
            // trip that is still open – one that has not come back to where it started – instead of starting a second one.
            // Only when the new flights really carry on from where that trip stands: they start at the airport
            // its last flight landed at. A one-way trip does not swallow the next, unrelated one.
            let next = store.flights.filter { abs($0.sortDate.timeIntervalSince(t.start)) < 60 }.min { $0.sortDate < $1.sortDate }
            if let next, let open = trips.first(where: { trip in
                let gap = t.start.timeIntervalSince(trip.end)
                guard t.start > trip.start, gap > -86400, gap < 21 * 86400 else { return false }
                let legs = flights(for: trip, in: store)
                guard let first = legs.first, let last = legs.last else { return false }
                return last.arrival.code != first.departure.code && (home.isEmpty || last.arrival.code != home)
                    && next.departure.code == last.arrival.code
            }) {
                var trip = open
                trip.end = max(trip.end, t.end)
                // The checklist was made for the trip as it was. What the longer trip needs in addition comes in –
                // and nothing the traveller removed from the list comes back.
                if trip.end != open.end, let prep = trip.prep {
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
            let own = store.flights.filter { !covered.contains($0.id) && $0.sortDate >= t.start.addingTimeInterval(-60) && $0.sortDate <= t.end }
            if !own.isEmpty, own.allSatisfy({ gone[Self.declinedMark($0.id).uuidString] != nil }) { continue }
            let key = String(Int(t.start.timeIntervalSince1970 / 3600))
            guard !known.contains(key) else { continue }
            known.append(key)
            UserDefaults.standard.set(Array(known.suffix(200)), forKey: "autoTrips")
            var trip = t
            // the same flights give the same trip on every device, so two devices cannot create it twice
            trip.id = Self.autoID(key)
            guard !trips.contains(where: { $0.id == trip.id }) else { continue }
            trip.prep = TripPrep.items(days: trip.days, abroad: flights(for: trip, in: store).contains { AirportBuffer.isInternational($0) })
            upsert(trip)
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
    func addEssentials(_ items: [PackItem]) {
        for var trip in trips where trip.end >= Date() {
            let existing = Set(trip.packing.map { $0.name.lowercased() })
            let new = items.filter { !existing.contains($0.name.lowercased()) }
            guard !new.isEmpty else { continue }
            trip.packing += new
            upsert(trip)
        }
    }

    /// `touch: false` for changes the app makes by itself (e.g. creating the checklist for home): they must not
    /// look newer than what the user changed on another device.
    func upsert(_ trip: Trip, touch: Bool = true) {
        var t = trip
        if touch { t.modified = Date() }
        if let i = trips.firstIndex(where: { $0.id == t.id }) { trips[i] = t } else { trips.append(t) }
        trips.sort { $0.start > $1.start }
        save()
        DeviceSync.scheduleSync()
        // a trip with a public page: the page follows what was changed
        if t.shareToken != nil { PushClient.scheduleSync() }
    }

    func delete(_ ids: [UUID]) {
        // a deleted trip's public page ends with it – also where another device still lists the trip
        for t in trips where ids.contains(t.id) { PushClient.revokeShare(t.shareToken) }
        // Its flights stay. Without a note the next look at the flights would make a new trip of them – at once
        // when the trip was made by hand, and after any change of the first flight's time otherwise.
        let marks = trips.filter { ids.contains($0.id) }.flatMap { flights(for: $0, in: FlightStore.shared) }.map { Self.declinedMark($0.id) }
        trips.removeAll { ids.contains($0.id) }
        save()
        DeviceSync.noteDeleted(ids + marks)
    }

    /// Result of a sync with the other devices.
    func replaceAll(_ merged: [Trip]) {
        let sorted = merged.sorted { $0.start > $1.start }
        guard sorted != trips else { return }
        trips = sorted
        save()
    }

    func flights(for trip: Trip, in store: FlightStore) -> [Flight] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: trip.start)
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: trip.end)) ?? trip.end
        return store.flights.filter { $0.sortDate >= start && $0.sortDate < end }.sorted { $0.sortDate < $1.sortDate }
    }

    /// Suggests trips from flights that are not yet part of a trip (flights within 21 days of each other).
    func suggestions(from store: FlightStore) -> [Trip] {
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
        return groups.map { g in
            // name: where you stayed longest (largest gap between landing and the next departure), not just the middle flight
            var best = g[0].arrival.displayCity
            var longest: TimeInterval = -1
            for (i, f) in g.enumerated() where i + 1 < g.count {
                let stay = g[i + 1].sortDate.timeIntervalSince(f.arrival.best ?? f.sortDate)
                if stay > longest && f.arrival.code != g[0].departure.code { longest = stay; best = f.arrival.displayCity }
            }
            return Trip(name: best, start: g.first!.sortDate, end: g.last!.arrival.best ?? g.last!.sortDate)
        }
        // only trips that are still ahead or running – past flights need no suggestion
        .filter { $0.end >= Date() }
    }
}

/// Files (boarding passes, bookings, …) stored per flight.
enum FlightDocs {
    static func folder(_ id: UUID) -> URL {
        let url = URL.documentsDirectory.appending(path: "docs/\(id.uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func list(_ id: UUID) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder(id), includingPropertiesForKeys: [.creationDateKey]))?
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
        return (try? FileManager.default.copyItem(at: source, to: target)) != nil
    }

    static func addImage(_ data: Data, to id: UUID) {
        let target = folder(id).appending(path: "Foto-\(Int(Date().timeIntervalSince1970)).jpg")
        try? data.write(to: target)
    }

    static func delete(_ url: URL) { try? FileManager.default.removeItem(at: url) }

    private static func place(_ id: UUID) -> URL { URL.documentsDirectory.appending(path: "docs/\(id.uuidString)") }

    /// Everything kept for a flight that no longer exists. Left behind, the files stayed in the app's storage and in
    /// every backup of the phone, with no page left that shows them.
    static func removeAll(for id: UUID) { try? FileManager.default.removeItem(at: place(id)) }

    /// One entry was folded into another or replaced by it: its documents go along to the entry that stays.
    static func move(from old: UUID, to kept: UUID) {
        guard old != kept else { return }
        let files = (try? FileManager.default.contentsOfDirectory(at: place(old), includingPropertiesForKeys: nil)) ?? []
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
        if !left { removeAll(for: old) }
    }
}
