import Foundation
import EventKit
import CryptoKit
import SwiftUI

/// The entire selection of fields allowed into a potentially shared calendar.
struct CalendarEntry {
    let key: String
    let title: String
    let start: Date
    let end: Date
    let timeZone: TimeZone?
    let location: String
    let notes: String?

    init(_ f: Flight, departure: Date, arrival: Date) {
        key = f.id.uuidString
        title = "✈️ \(f.number) \(f.departure.code) → \(f.arrival.code)"
        start = departure
        end = arrival
        timeZone = f.departure.tz
        location = f.departure.name ?? f.departure.code
        var lines = [String(localized: "Abflug \(Fmt.time(departure, f.departure.tz)) (\(f.departure.displayCity)), Ankunft \(Fmt.time(arrival, f.arrival.tz)) (\(f.arrival.displayCity)) – Ortszeiten")]
        if let t = f.departure.terminal { lines.append(String(localized: "Terminal \(t)")) }
        if let g = f.departure.gate { lines.append(String(localized: "Gate \(g)")) }
        notes = lines.joined(separator: "\n")
    }

    init(_ b: TravelBooking) {
        key = "booking-" + b.id.uuidString
        title = "🏨 \(b.name)"
        start = b.startDay
        end = b.endDay
        timeZone = nil
        location = b.address.isEmpty ? b.city : b.address
        notes = nil
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Stable for the same record across devices. A title, time or cached EventKit ID alone is never proof.
    private static func marker(for key: String) -> URL {
        URL(string: "awaymate://calendar/" + digest(key))!
    }
    var marker: URL { Self.marker(for: key) }

    static func owns(_ url: URL?, key: String, calendar: String?, destination: String) -> Bool {
        !destination.isEmpty && calendar == destination && url == marker(for: key)
    }

    var fingerprint: String {
        Self.digest([title, String(start.timeIntervalSince1970), String(end.timeIntervalSince1970),
                     timeZone?.identifier ?? "", location, notes ?? ""].joined(separator: "\u{1F}"))
    }
}

@MainActor
enum CalendarSync {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "calendarSync") }
    private static let store = EKEventStore()
    private static var destination: String {
        get { UserDefaults.standard.string(forKey: "calendarDestination") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "calendarDestination") }
    }
    private static var map: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "calendarEvents") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "calendarEvents") }
    }
    private static var said: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "calendarWritten") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "calendarWritten") }
    }
    private static var looked: Date?
    static let accessChanged = Notification.Name("calendarAccessChanged")

    static func requestAccess() async -> Bool {
        let granted = (try? await store.requestFullAccessToEvents()) ?? false
        NotificationCenter.default.post(name: accessChanged, object: nil)
        return granted
    }

    static var choices: [EKCalendar] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return store.calendars(for: .event).filter(\.allowsContentModifications)
    }

    static func select(_ id: String) async {
        guard enabled, id != destination, id.isEmpty || choices.contains(where: { $0.calendarIdentifier == id }) else { return }
        removeAll()
        destination = id
        await sync(FlightStore.shared.flights, bookings: BookingStore.shared.bookings)
    }

    private static func owned(_ event: EKEvent, key: String) -> Bool {
        event.calendar?.allowsContentModifications == true && !event.hasRecurrenceRules && !event.hasAttendees &&
            CalendarEntry.owns(event.url, key: key, calendar: event.calendar?.calendarIdentifier, destination: destination)
    }

    private static func existing(_ id: String?, key: String) -> EKEvent? {
        guard let id, let event = store.event(withIdentifier: id), owned(event, key: key) else { return nil }
        return event
    }

    private static func failed() {
        PersistenceFailure.warn(String(localized: "Der Kalender konnte nicht vollständig aktualisiert werden. Prüfe deine Termine und die Kalenderfreigabe."))
    }

    /// Only look for marked copies in the chosen calendar. Another device might have written them first.
    private static func written(until end: Date, in calendar: EKCalendar) -> [URL: [EKEvent]] {
        let from = Date().addingTimeInterval(-3 * 86400)
        let to = min(max(end, from).addingTimeInterval(2 * 86400), from.addingTimeInterval(4 * 365 * 86400))
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: [calendar])
        var found: [URL: [EKEvent]] = [:]
        for event in store.events(matching: predicate) {
            guard let url = event.url, url.scheme == "awaymate", url.host == "calendar" else { continue }
            found[url, default: []].append(event)
        }
        return found
    }

    static func sync(_ flights: [Flight], bookings: [TravelBooking]) async {
        guard enabled, !destination.isEmpty, !StoreLock.waiting,
              let calendar = choices.first(where: { $0.calendarIdentifier == destination }) else { return }
        var ids = map
        var wrote = said
        var entries = flights.compactMap { f -> CalendarEntry? in
            guard !f.isPast, f.normalizedStatus != .canceled, let dep = f.departure.best,
                  let arr = f.arrival.best, arr > dep else { return nil }
            return CalendarEntry(f, departure: dep, arrival: arr)
        }
        for b in bookings where b.kind == .hotel && !b.cancelled && b.endDay > Date().addingTimeInterval(-86400) {
            entries.append(CalendarEntry(b))
        }
        let missing = entries.contains { existing(ids[$0.key], key: $0.key) == nil }
        var others: [URL: [EKEvent]] = [:]
        if missing || looked.map({ Date().timeIntervalSince($0) > 600 }) ?? true {
            others = written(until: entries.map(\.end).max() ?? Date(), in: calendar)
            looked = Date()
        }

        var alive = Set<String>()
        for entry in entries {
            let key = entry.key
            guard alive.insert(key).inserted else { continue }
            let before = existing(ids[key], key: key)
            var twins = (others[entry.marker] ?? []).filter { owned($0, key: key) }
            if let before, !twins.contains(where: { $0.eventIdentifier == before.eventIdentifier }) { twins.append(before) }
            // Devices agree on the same copy. Only remove a duplicate that we also tracked locally.
            func rank(_ e: EKEvent) -> String { e.calendarItemExternalIdentifier ?? e.eventIdentifier ?? "" }
            var keep = twins.min { rank($0) < rank($1) }
            if let before, let keepID = keep?.eventIdentifier, before.eventIdentifier != keepID {
                do { try store.remove(before, span: .thisEvent) }
                catch { failed(); keep = before }
            }
            // Some providers discard URL fields. Never replace such an event on each refresh.
            if keep == nil, let id = ids[key], store.event(withIdentifier: id) != nil {
                failed()
                continue
            }
            let wish = entry.fingerprint
            if let id = keep?.eventIdentifier {
                ids[key] = id
                // Leave changes made by hand or by another device alone until our data changes.
                if before == nil || wrote[key] == wish {
                    wrote[key] = wish
                    continue
                }
            }
            let event = keep ?? EKEvent(eventStore: store)
            if keep == nil { event.calendar = calendar }
            event.url = entry.marker
            event.title = entry.title
            event.isAllDay = entry.timeZone == nil
            event.timeZone = entry.timeZone
            event.startDate = entry.start
            event.endDate = entry.end
            event.location = entry.location
            event.notes = entry.notes
            do {
                try store.save(event, span: .thisEvent)
                ids[key] = event.eventIdentifier
                wrote[key] = wish
            } catch { failed() }
        }

        for (key, id) in ids where !alive.contains(key) {
            if let event = existing(id, key: key), let end = event.endDate, end > Date() {
                do { try store.remove(event, span: .thisEvent) }
                catch { failed(); continue }
            }
            ids[key] = nil
        }
        if ids != map { map = ids }
        wrote = wrote.filter { alive.contains($0.key) }
        if wrote != said { said = wrote }
    }

    static func removeAll() {
        if !destination.isEmpty, !map.isEmpty {
            if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
                for (key, id) in map {
                    guard let event = existing(id, key: key) else { continue }
                    do { try store.remove(event, span: .thisEvent) }
                    catch { failed() }
                }
            } else { failed() }
        }
        map = [:]
        said = [:]
        destination = ""
        looked = nil
    }
}

struct CalendarDestinationPicker: View {
    @AppStorage("calendarDestination") private var destination = ""
    @State private var calendars: [EKCalendar] = []

    var body: some View {
        Picker("Zielkalender", selection: Binding(get: {
            calendars.contains(where: { $0.calendarIdentifier == destination }) ? destination : ""
        }, set: { id in
            Task { await CalendarSync.select(id) }
        })) {
            Text("Kalender auswählen").tag("")
            ForEach(calendars, id: \.calendarIdentifier) { calendar in
                Text(verbatim: "\(calendar.title ?? "") · \(calendar.source?.title ?? "")").tag(calendar.calendarIdentifier as String)
            }
        }
        .onAppear { calendars = CalendarSync.choices }
        .onReceive(NotificationCenter.default.publisher(for: CalendarSync.accessChanged)) { _ in calendars = CalendarSync.choices }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in calendars = CalendarSync.choices }
        Text("Wer den Kalender sieht, sieht auch Reisezeiten und Orte. Notizen und Buchungscodes bleiben privat. Prüfe ältere Einträge selbst, da sie noch solche Angaben enthalten können.")
            .font(.caption).foregroundStyle(.secondary)
    }
}

/// Finds flights in the iPhone calendar (entries made by airlines, travel agencies or by hand).
@MainActor
enum CalendarImport {
    /// Three capital letters that are far more often a word than an airport, although an airport with that code
    /// exists: what the mail import already skips (weekdays, months, PNR, THE, FOR, AND, PDF …), plus time zone
    /// names and a few short forms calendar entries are full of ("DEP 07:15", "ARR 09:40", "TEL", "USA").
    /// The price: a flight to one of the few real airports among them (FOR Fortaleza, SAT San Antonio) is no longer
    /// read from the calendar entry alone. That is better than a flight to Pointe Noire because the note said "PNR".
    private static let notAirports: Set<String> = FlightTextParser.notAirports.union([
        "EST", "CDT", "MST", "MDT", "PDT", "BST", "JST", "SGT", "AST", "WET", "GST", "HST",
        "USA", "DEP", "ARR", "AIR", "TEL", "VIP",
    ])

    /// Calendar events from two years back to one year ahead that look like flights.
    static func scan() async throws -> [FlightCandidate] {
        let store = EKEventStore()
        guard (try? await store.requestFullAccessToEvents()) == true else {
            throw AIClient.Failure(message: String(localized: "Kein Zugriff auf den Kalender. Erlaube ihn in den iPhone-Einstellungen → Awaymate → Kalender (Vollzugriff)."))
        }
        let now = Date()
        let ownEvents = Set((UserDefaults.standard.dictionary(forKey: "calendarEvents") as? [String: String] ?? [:]).values)
        let numberRegex = try NSRegularExpression(pattern: MailAI.flightNumberPattern)
        let codeRegex = try NSRegularExpression(pattern: "\\b[A-Z]{3}\\b")
        var found: [String: FlightCandidate] = [:]

        // EventKit only searches up to four years per query – go year by year
        for offset in [-2, -1, 0] {
            guard let from = Calendar.current.date(byAdding: .year, value: offset, to: now),
                  let to = Calendar.current.date(byAdding: .year, value: 1, to: from) else { continue }
            let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)
            for event in store.events(matching: predicate) {
                // skip all-day entries and the ones Awaymate wrote itself
                guard !(event.url?.scheme == "awaymate" && event.url?.host == "calendar"), !event.isAllDay, let id = event.eventIdentifier, !ownEvents.contains(id),
                      let title = event.title, let start = event.startDate else { continue }
                let text = [title, event.location ?? "", event.notes ?? ""].joined(separator: "\n")
                let range = NSRange(text.startIndex..., in: text)
                guard let m = numberRegex.firstMatch(in: text, range: NSRange(title.startIndex..., in: title)) ?? numberRegex.firstMatch(in: text, range: range),
                      let r = Range(m.range, in: text) else { continue }
                let number = FlightStore.normalizedNumber(String(text[r]))
                guard FlightTextParser.airlines.contains(String(number.prefix(2))) else { continue }

                // airports: three-letter codes that really exist and are not ordinary words, in the order they appear
                var airports: [String] = []
                for c in codeRegex.matches(in: text, range: range) {
                    guard let cr = Range(c.range, in: text) else { continue }
                    let code = String(text[cr])
                    if !airports.contains(code), !notAirports.contains(code), AirportLookup.bundledInfo(code)?.lat != nil { airports.append(code) }
                    if airports.count == 2 { break }
                }
                let depTZ = airports.first.flatMap { AirportLookup.bundledInfo($0)?.timeZone }.flatMap(TimeZone.init(identifier:)) ?? event.timeZone ?? .current
                let arrTZ = airports.dropFirst().first.flatMap { AirportLookup.bundledInfo($0)?.timeZone }.flatMap(TimeZone.init(identifier:)) ?? depTZ

                // the day of the flight is the local day at the departure airport
                var depCal = Calendar(identifier: .gregorian)
                depCal.timeZone = depTZ
                let day = depCal.dateComponents([.year, .month, .day, .hour, .minute], from: start)
                // built with the same (Gregorian) calendar the numbers were read with, in the phone's time zone
                var here = Calendar(identifier: .gregorian)
                here.timeZone = .current
                guard let noon = here.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) else { continue }
                var c = FlightCandidate(number: number, date: noon, source: String(localized: "Kalender: \(title)"), airports: airports)
                c.departureTime = String(format: "%02d:%02d", day.hour ?? 0, day.minute ?? 0)
                if let end = event.endDate, end > start, end.timeIntervalSince(start) < 20 * 3600 {
                    var arrCal = Calendar(identifier: .gregorian)
                    arrCal.timeZone = arrTZ
                    let a = arrCal.dateComponents([.year, .month, .day, .hour, .minute], from: end)
                    c.arrivalTime = String(format: "%02d:%02d", a.hour ?? 0, a.minute ?? 0)
                    // arrival on another local day than the departure
                    if let d0 = depCal.date(from: DateComponents(year: day.year, month: day.month, day: day.day)),
                       let d1 = depCal.date(from: DateComponents(year: a.year, month: a.month, day: a.day)) {
                        c.arrivalDayOffset = Int((d1.timeIntervalSince(d0) / 86400).rounded())
                    }
                }
                // an entry with both airports is good enough to import without asking the flight data service
                c.aiVerified = airports.count == 2
                found[c.id] = c
            }
        }
        return found.values.sorted { $0.date > $1.date }
    }
}
