import Foundation
/// "18:59" in the airport's local time zone (falls back to the phone's zone).
func airportTime(_ date: Date, _ tz: String?) -> String {
    let f = DateFormatter()
    f.locale = .current          // 24-hour or 12-hour, as the iPhone is set
    f.timeZone = tz.flatMap(TimeZone.init(identifier:)) ?? .current
    f.setLocalizedDateFormatFromTemplate("jmm")
    return f.string(from: date)
}

#if canImport(ActivityKit)
import ActivityKit
#endif

/// Data shared between the app and its widgets via the App Group.
struct WidgetFlight: Codable, Hashable, Identifiable {
    var id: String
    var number: String
    var from: String
    var to: String
    var fromCity: String
    var toCity: String
    var departure: Date
    var arrival: Date
    var gate: String?
    var terminal: String?
    var status: String
    var delayMinutes: Int
    /// Check-in desks (shown until departure)
    var checkIn: String? = nil
    var fromTZ: String? = nil
    var toTZ: String? = nil

    var departureTime: String { airportTime(departure, fromTZ) }
    var arrivalTime: String { airportTime(arrival, toTZ) }
    var departureDateAndTime: String {
        let f = DateFormatter()
        f.timeZone = fromTZ.flatMap(TimeZone.init(identifier:)) ?? .current
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: departure)
    }
}

enum SharedStore {
    static let group = "group.com.nobody430.skylog"
    private static let key = "upcomingFlights"

    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func write(_ flights: [WidgetFlight]) {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        defaults.set(try? e.encode(flights), forKey: key)
    }

    static func read() -> [WidgetFlight] {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let data = defaults.data(forKey: key), let list = try? d.decode([WidgetFlight].self, from: data) else { return [] }
        return list
    }
}

/// The first and last day of a trip are calendar days ("10 Nov"), wherever the phone is. A day is stored as noon UTC
/// of that date: every build and the server read that as the same date in (nearly) any time zone. Builds before this
/// stored moments instead – a first departure, a last arrival, the time of day a trip was made at – and read them in
/// the phone's own time zone, so after a long flight a trip began or ended a day off. Such a moment is still
/// understood (`index`), and the app turns it into a day the first time it sees it (TripStore.settleDays).
enum TripDay {
    private static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }

    /// Stored in the form of a day (noon UTC)?
    static func isDay(_ d: Date) -> Bool {
        abs(d.timeIntervalSince1970.truncatingRemainder(dividingBy: 86400)) == 43200
    }

    /// The calendar day (days since 1970) a stored trip date means.
    static func index(_ d: Date) -> Int {
        let t = d.timeIntervalSince1970
        let rest = t.truncatingRemainder(dividingBy: 86400)
        // noon UTC is a day; so is midnight UTC, which the server wrote for a phone so far east that noon would not do
        if abs(rest) == 43200 || rest == 0 { return Int(floor(t / 86400)) }
        // a moment from an earlier build: the day it falls on here
        return index(d, in: .current)
    }

    /// The calendar day of a moment in a time zone.
    static func index(_ moment: Date, in zone: TimeZone) -> Int {
        Int(floor((moment.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: moment))) / 86400))
    }

    /// Today, here.
    static var today: Int { index(Date(), in: .current) }

    /// A day in the form it is stored in.
    static func stored(_ index: Int) -> Date { Date(timeIntervalSince1970: Double(index) * 86400 + 43200) }

    /// The day a date picker or "now" means in the phone's time zone, in the stored form.
    static func stored(local: Date) -> Date { stored(index(local, in: .current)) }

    /// Start of that calendar day in the phone's current time zone (for display, date pickers and counting).
    static func local(_ index: Int) -> Date {
        let c = utc.dateComponents([.year, .month, .day], from: stored(index))
        var here = Calendar(identifier: .gregorian)
        here.timeZone = .current
        return here.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? stored(index)
    }

    /// "2026-11-10"
    static func key(_ index: Int) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: stored(index))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// A trip as the countdown widget needs it: name, first and last day (as the app stores them, see TripDay).
struct WidgetTrip: Codable, Hashable {
    var name: String
    var start: Date
    var end: Date
    var flights: Int

    /// Start of the first and of the last day in the phone's time zone.
    var startDay: Date { TripDay.local(TripDay.index(start)) }
    var endDay: Date { TripDay.local(TripDay.index(end)) }
}

extension SharedStore {
    private static let tripsKey = "upcomingTrips"

    static func writeTrips(_ trips: [WidgetTrip]) {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        defaults.set(try? e.encode(trips), forKey: tripsKey)
    }

    static func readTrips() -> [WidgetTrip] {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let data = defaults.data(forKey: tripsKey), let list = try? d.decode([WidgetTrip].self, from: data) else { return [] }
        return list
    }
}

#if canImport(ActivityKit)
struct FlightActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var status: String
        var departure: Date
        var arrival: Date
        var gate: String?
        var terminal: String?
        var delayMinutes: Int
        var belt: String?
        var inAir: Bool
        /// e.g. "Zubringer in der Luft aus ORD" (optional, may be missing in server pushes)
        var inbound: String? = nil
        var inboundWarn: Bool? = nil
        /// Arrival delay in minutes (negative = early); nil when unknown
        var arrivalDelay: Int? = nil
        /// true once the flight has landed (optional, may be missing in server pushes – then `status` is checked)
        var landed: Bool? = nil
        /// Check-in desks; only set until the flight has left (optional, may be missing in server pushes)
        var checkIn: String? = nil
        /// Expected touch-down on the runway (the arrival time is at the gate); optional, may be missing in server pushes
        var landing: Date? = nil
    }

    var flightID: String
    var flightNumber: String
    var from: String
    var to: String
    var fromCity: String
    var toCity: String
    /// Airport time zones, so times show in local airport time (like on the boarding pass)
    var fromTZ: String? = nil
    var toTZ: String? = nil
}
#endif
