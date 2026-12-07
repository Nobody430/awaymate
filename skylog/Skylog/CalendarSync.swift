import Foundation
import EventKit
import CryptoKit

/// Writes upcoming flights (and hotel stays) into the iPhone calendar and keeps them up to date.
@MainActor
enum CalendarSync {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "calendarSync") }
    private static let store = EKEventStore()

    private static var map: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "calendarEvents") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "calendarEvents") }
    }

    /// Asks for calendar access; returns false if the user declined.
    static func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    /// What this device last wrote into each entry, as a fingerprint (see `sync`).
    private static var said: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "calendarWritten") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "calendarWritten") }
    }
    private static func fingerprint(_ parts: [String]) -> String {
        SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// When the calendar was last searched for entries of another device (see `written`).
    private static var looked: Date?

    /// What is in the calendar and looks like an entry of Awaymate (by the title), by title. Another of the owner's
    /// devices may write the same flights and stays into the same calendar – iCloud carries its entries here – and
    /// this is how they are found: the list of this device's own entries knows nothing of them.
    /// Only the calendar this device writes to is looked at: an entry in another one – the calendar of a fellow
    /// traveller that is shared with this phone – belongs to someone else and is neither taken over nor touched.
    private static func written(until end: Date, in calendar: EKCalendar) -> [String: [EKEvent]] {
        let from = Date().addingTimeInterval(-3 * 86400)
        // (the calendar looks at four years at most in one go)
        let to = min(max(end, from).addingTimeInterval(2 * 86400), from.addingTimeInterval(4 * 365 * 86400))
        var found: [String: [EKEvent]] = [:]
        for e in store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil)) {
            guard let title = e.title, title.hasPrefix("✈️ ") || title.hasPrefix("🏨 "),
                  e.calendar?.allowsContentModifications == true,
                  e.calendar?.calendarIdentifier == calendar.calendarIdentifier else { continue }
            found[title, default: []].append(e)
        }
        return found
    }

    /// Of several entries that say the same thing, the one this device goes by: the one with the smallest identifier
    /// the calendar service gave it. That identifier is the same on every device, so all of them settle on the same
    /// entry. A device only ever removes the entry it wrote itself (`own`), when another one is the one to keep –
    /// never somebody else's: two devices cannot delete each other's entries in turn, and an entry of another
    /// person in a shared calendar stays.
    private static func settle(_ own: EKEvent?, _ twins: [EKEvent]) -> (keep: EKEvent?, removed: String?) {
        var all = twins
        if let own, !all.contains(where: { $0.eventIdentifier == own.eventIdentifier }) { all.append(own) }
        func rank(_ e: EKEvent) -> String { e.calendarItemExternalIdentifier ?? e.eventIdentifier ?? "" }
        guard let keep = all.min(by: { rank($0) < rank($1) }) else { return (nil, nil) }
        guard let own, let mine = own.eventIdentifier, mine != keep.eventIdentifier else { return (keep, nil) }
        // (when it cannot be removed, this device stays with its own entry)
        guard (try? store.remove(own, span: .thisEvent)) != nil else { return (own, nil) }
        return (keep, mine)
    }

    static func sync(_ flights: [Flight], bookings: [TravelBooking]) async {
        guard enabled, EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let calendar = store.defaultCalendarForNewEvents else { return }
        var ids = map
        var alive: Set<String> = []
        var wrote = said
        let ahead = flights.filter { f in
            guard !f.isPast, f.normalizedStatus != .canceled, let dep = f.departure.best, let arr = f.arrival.best else { return false }
            return arr > dep
        }
        let stays = bookings.filter { $0.kind == .hotel && !$0.cancelled && $0.endDay > Date().addingTimeInterval(-86400) }
        // Two devices, one calendar: before this device writes an entry it takes the one that is there already
        // (same title, same start), and where it wrote a second one before, it removes its own. The calendar is
        // searched when an entry of this device is missing, and otherwise every ten minutes – not with every refresh.
        let missing = ahead.contains { f in ids[f.id.uuidString].flatMap { store.event(withIdentifier: $0) } == nil }
            || stays.contains { b in ids["booking-" + b.id.uuidString].flatMap { store.event(withIdentifier: $0) } == nil }
        var others: [String: [EKEvent]] = [:]
        if missing || looked.map({ Date().timeIntervalSince($0) > 600 }) ?? true {
            let last = (ahead.compactMap { $0.arrival.best } + stays.map(\.endDay)).max() ?? Date()
            others = written(until: last, in: calendar)
            looked = Date()
        }
        // which entry belongs to which flight or stay here, and what was removed in this run
        var owner: [String: String] = [:]
        for (key, id) in ids { owner[id] = key }
        var gone: Set<String> = []

        for f in ahead {
            guard let dep = f.departure.best, let arr = f.arrival.best, arr > dep else { continue }
            let key = f.id.uuidString
            alive.insert(key)
            let title = "✈️ \(f.number) \(f.departure.code) → \(f.arrival.code)"
            let twins = (others[title] ?? []).filter { e in
                guard !e.isAllDay, let start = e.startDate, let id = e.eventIdentifier, !gone.contains(id) else { return false }
                return abs(start.timeIntervalSince(dep)) < 60 && (owner[id] ?? key) == key
            }
            let before = ids[key].flatMap { store.event(withIdentifier: $0) }
            let settled = settle(before, twins)
            if let removed = settled.removed { gone.insert(removed) }
            if let id = settled.keep?.eventIdentifier { ids[key] = id; owner[id] = key }
            let event = settled.keep ?? EKEvent(eventStore: store)
            var notes = [String(localized: "Abflug \(Fmt.time(dep, f.departure.tz)) (\(f.departure.displayCity)), Ankunft \(Fmt.time(arr, f.arrival.tz)) (\(f.arrival.displayCity)) – Ortszeiten")]
            if let t = f.departure.terminal { notes.append(String(localized: "Terminal \(t)")) }
            if let g = f.departure.gate { notes.append(String(localized: "Gate \(g)")) }
            if !f.seat.isEmpty { notes.append(String(localized: "Sitz \(f.seat)")) }
            if !f.notes.isEmpty { notes.append(f.notes) }
            let text = notes.joined(separator: "\n")
            let wish = fingerprint([title, String(dep.timeIntervalSince1970), String(arr.timeIntervalSince1970), text])
            if event.title == title, event.startDate == dep, event.endDate == arr, event.notes == text {
                wrote[key] = wish
                continue
            }
            // An entry just taken over from another device is taken as it is. And an entry that someone else changed
            // since this device last wrote it – another device that knows more or less, or the traveller by hand –
            // is left alone as long as nothing changed here: two devices must not overwrite each other in turn.
            if settled.keep != nil, before == nil || wrote[key] == wish {
                wrote[key] = wish
                continue
            }
            event.calendar = event.calendar ?? calendar
            event.title = title
            event.startDate = dep
            event.endDate = arr
            event.timeZone = f.departure.tz
            event.location = f.departure.name ?? f.departure.code
            event.notes = text
            if (try? store.save(event, span: .thisEvent)) != nil, let id = event.eventIdentifier {
                ids[key] = id; owner[id] = key; wrote[key] = wish
            }
        }

        for b in stays {
            let key = "booking-" + b.id.uuidString
            alive.insert(key)
            let title = "🏨 \(b.name)"
            let twins = (others[title] ?? []).filter { e in
                guard e.isAllDay, let start = e.startDate, let id = e.eventIdentifier, !gone.contains(id) else { return false }
                return Calendar.current.isDate(start, inSameDayAs: b.startDay) && (owner[id] ?? key) == key
            }
            let before = ids[key].flatMap { store.event(withIdentifier: $0) }
            let settled = settle(before, twins)
            if let removed = settled.removed { gone.insert(removed) }
            if let id = settled.keep?.eventIdentifier { ids[key] = id; owner[id] = key }
            let event = settled.keep ?? EKEvent(eventStore: store)
            let place = b.address.isEmpty ? b.city : b.address
            let notes: String? = b.bookingReference.isEmpty ? nil : String(localized: "Buchung \(b.bookingReference)")
            let wish = fingerprint([title, String(TravelBooking.dayIndex(b.start)), String(TravelBooking.dayIndex(b.end)), place, notes ?? ""])
            // Unchanged only when the last day, the place and the notes are the same too: a stay that was extended
            // (one more camper night) or moved must reach the calendar. The calendar keeps whole days for an all-day
            // entry and need not hand back the exact moment that was written, so the end is compared by its day.
            if event.title == title, event.startDate == b.startDay, event.isAllDay,
               let end = event.endDate, Calendar.current.isDate(end, inSameDayAs: b.endDay),
               (event.location ?? "") == place, (event.notes ?? "") == (notes ?? "") {
                wrote[key] = wish
                continue
            }
            // (taken over or changed by someone else: left alone, as for the flights above)
            if settled.keep != nil, before == nil || wrote[key] == wish {
                wrote[key] = wish
                continue
            }
            event.calendar = event.calendar ?? calendar
            event.title = title
            event.isAllDay = true
            event.startDate = b.startDay
            event.endDate = b.endDay
            event.location = place
            event.notes = notes
            if (try? store.save(event, span: .thisEvent)) != nil, let id = event.eventIdentifier {
                ids[key] = id; owner[id] = key; wrote[key] = wish
            }
        }

        // deleted or cancelled flights disappear from the calendar again
        for (key, id) in ids where !alive.contains(key) {
            if let e = store.event(withIdentifier: id), e.endDate > Date() { try? store.remove(e, span: .thisEvent) }
            ids[key] = nil
        }
        map = ids
        wrote = wrote.filter { alive.contains($0.key) }
        if wrote != said { said = wrote }
    }

    /// Removes everything Awaymate put into the calendar (when the option is switched off).
    static func removeAll() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        for id in map.values { if let e = store.event(withIdentifier: id) { try? store.remove(e, span: .thisEvent) } }
        map = [:]
        said = [:]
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
                guard !event.isAllDay, let id = event.eventIdentifier, !ownEvents.contains(id),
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
