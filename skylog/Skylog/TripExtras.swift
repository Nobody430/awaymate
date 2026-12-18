import Foundation
import CoreLocation
import CoreTransferable
import UniformTypeIdentifiers

// MARK: - Things that do not add up in a trip

/// Looks at the flights and stays of a trip and names what does not fit together.
@MainActor
enum TripCheck {
    struct Issue: Identifiable {
        let id: String
        let icon: String
        let text: String
        var serious = false
        /// A night without a stay: the first night of the gap (day index). The hint is named by where the gap ends;
        /// a tick counts while the gap does not begin earlier than when it was set.
        var since: Int? = nil
    }

    private static let utc = TimeZone(identifier: "UTC")!

    private static func day(_ date: Date, _ tz: TimeZone) -> Int {
        Int(floor((date.timeIntervalSince1970 + Double(tz.secondsFromGMT(for: date))) / 86400))
    }

    private static func label(_ day: Int) -> String {
        Date(timeIntervalSince1970: Double(day) * 86400 + 43200)
            .formatted(Date.FormatStyle(timeZone: utc).day().month(.abbreviated))
    }

    static func issues(trip: Trip, flights: [Flight], bookings: [TravelBooking]) -> [Issue] {
        var out: [Issue] = []
        let now = Date()
        let today = day(now, .current)
        let hotels = bookings.filter { $0.kind == .hotel && !$0.cancelled }
            .sorted { $0.start < $1.start }
        let flights = flights.filter { $0.normalizedStatus != .canceled }.sorted { $0.sortDate < $1.sortDate }

        // Passport
        let abroad = flights.contains { AirportBuffer.isInternational($0) }
        if abroad, !trip.isOver, let expiry = Passport.expiry {
            let text = expiry.formatted(date: .abbreviated, time: .omitted)
            if expiry < trip.endDay {
                // an id of its own: ticked off as "less than six months" must not hide this more serious one
                out.append(Issue(id: "pass-expired", icon: "person.text.rectangle",
                                 text: String(localized: "Dein Pass läuft am \(text) ab, also vor dem Ende dieser Reise."), serious: true))
            } else if let limit = Calendar.current.date(byAdding: .month, value: 6, to: trip.endDay), expiry < limit {
                out.append(Issue(id: "pass", icon: "person.text.rectangle",
                                 text: String(localized: "Dein Pass ist am Ende dieser Reise weniger als 6 Monate gültig (bis \(text)). Viele Länder verlangen 6 Monate.")))
            }
        }

        // Another airport for the next flight
        for (a, b) in zip(flights, flights.dropFirst()) {
            guard let arr = a.arrival.best ?? a.arrival.scheduled, let dep = b.departure.best ?? b.departure.scheduled,
                  dep > now, a.arrival.code != b.departure.code else { continue }
            let gap = dep.timeIntervalSince(arr)
            guard gap > 0, gap < 3 * 86400 else { continue }
            out.append(Issue(id: "airport-\(a.id)", icon: "arrow.triangle.swap",
                             text: String(localized: "Du landest in \(a.arrival.code), \(b.number) startet aber in \(b.departure.code). Plane den Weg zwischen den Flughäfen ein."),
                             serious: gap < 8 * 3600))
        }

        // Arriving very late or very early
        for f in flights {
            guard let arr = f.arrival.best ?? f.arrival.scheduled, arr > now,
                  let hotel = HotelRoute.hotel(after: f, flights: flights) else { continue }
            let hour = Calendar.current.dateComponents(in: f.arrival.tz, from: arr).hour ?? 12
            let time = Fmt.time(arr, f.arrival.tz)
            if hour >= 22 || hour < 5 {
                out.append(Issue(id: "late-\(f.id)", icon: "moon.stars",
                                 text: String(localized: "\(f.number) landet erst um \(time). Sag \(hotel.name) Bescheid, dass du spät ankommst.")))
            } else if hour < 10, TravelBooking.dayIndex(hotel.start) == day(arr, f.arrival.tz) {
                out.append(Issue(id: "early-\(f.id)", icon: "sunrise",
                                 text: String(localized: "\(f.number) landet schon um \(time). Der Check-in bei \(hotel.name) ist meist erst am Nachmittag; frag nach Gepäckaufbewahrung.")))
            }
        }

        // Two stays at the same time
        for (i, a) in hotels.enumerated() {
            for b in hotels[(i + 1)...] {
                let from = max(TravelBooking.dayIndex(a.start), TravelBooking.dayIndex(b.start))
                let to = min(TravelBooking.dayIndex(a.end), TravelBooking.dayIndex(b.end))
                // the same dates twice are two rooms of one stay, not a mistake
                guard to > from, to > today,
                      !(TravelBooking.dayIndex(a.start) == TravelBooking.dayIndex(b.start) && TravelBooking.dayIndex(a.end) == TravelBooking.dayIndex(b.end)) else { continue }
                out.append(Issue(id: "overlap-\(a.id)-\(b.id)", icon: "bed.double",
                                 text: String(localized: "\(a.name) und \(b.name) überschneiden sich (\(to - from) Nächte ab \(label(from)))."), serious: true))
            }
        }

        // Nights without a place to sleep (only when stays are tracked at all)
        if !hotels.isEmpty {
            var first = trip.firstDay, last = trip.lastDay
            if let f = flights.first, let arr = f.arrival.best ?? f.arrival.scheduled { first = day(arr, f.arrival.tz) }
            if let l = flights.last, flights.count > 1, let dep = l.departure.best ?? l.departure.scheduled,
               l.arrival.code == flights[0].departure.code || l.arrival.code == HotelRoute.homeAirport {
                last = day(dep, l.departure.tz)
            }
            let inAir = flights.compactMap { f -> Range<Int>? in
                guard let dep = f.departure.best ?? f.departure.scheduled, let arr = f.arrival.best ?? f.arrival.scheduled else { return nil }
                let a = day(dep, f.departure.tz), b = day(arr, f.arrival.tz)
                return b > a ? a..<b : nil
            }
            let overnight = bookings.compactMap { b -> Range<Int>? in
                guard !b.cancelled, [TravelBooking.Kind.hotel, .train, .bus, .ferry].contains(b.kind) else { return nil }
                let start = TravelBooking.dayIndex(b.start), end = TravelBooking.dayIndex(b.end)
                return end > start ? start..<end : nil
            }
            // Walk the covered intervals, not every day of a possibly long or incorrectly dated trip.
            var from = max(first, today)
            func gap(until end: Int) {
                guard end > from else { return }
                let count = end - from
                let text = count == 1
                    ? String(localized: "Für die Nacht vom \(label(from)) auf den \(label(end)) ist keine Unterkunft eingetragen.")
                    : String(localized: "Für \(count) Nächte ab dem \(label(from)) ist keine Unterkunft eingetragen.")
                // The end stays the same as time passes, so an acknowledged gap stays acknowledged.
                out.append(Issue(id: "night-\(end)", icon: "moon.zzz", text: text, since: from))
            }
            for covered in (inAir + overnight).sorted(by: { $0.lowerBound < $1.lowerBound }) {
                if from >= last || covered.lowerBound >= last { break }
                gap(until: covered.lowerBound)
                from = max(from, covered.upperBound)
            }
            gap(until: last)
        }
        return out
    }
}

// MARK: - Passport

enum Passport {
    static let key = "passportExpiry"
    private static var format: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    static var expiry: Date? {
        get { UserDefaults.standard.string(forKey: key).flatMap { format.date(from: $0) } }
        set { UserDefaults.standard.set(newValue.map { format.string(from: $0) }, forKey: key) }
    }
}

// MARK: - Country facts

extension CountryInfo {
    enum Tip {
        case none, round, ten, twenty
        var label: String {
            switch self {
            case .none: String(localized: "nicht üblich")
            case .round: String(localized: "aufrunden oder 5–10 Prozent")
            case .ten: String(localized: "rund 10 Prozent")
            case .twenty: String(localized: "15–20 Prozent")
            }
        }
    }

    /// Emergency numbers: one number for everything, or "police/ambulance".
    private static let emergency: [String: String] = [
        "CH": "117/144", "DE": "110/112", "AT": "133/144", "FR": "112", "IT": "112", "ES": "112", "PT": "112", "NL": "112",
        "BE": "112", "GR": "112", "IE": "112", "GB": "999", "HR": "112", "CY": "112", "MT": "112", "DK": "112", "SE": "112",
        "NO": "112/113", "IS": "112", "PL": "112", "CZ": "112", "HU": "112", "TR": "112", "US": "911", "CA": "911", "MX": "911",
        "AR": "911/107", "BR": "190/192", "CL": "133/131", "CO": "123", "PE": "105/106", "UY": "911", "AE": "999/998",
        "QA": "999", "EG": "122/123", "MA": "19/15", "ZA": "10111/10177", "KE": "999", "TH": "191/1669", "ID": "110/118",
        "SG": "999/995", "MY": "999", "VN": "113/115", "PH": "911", "JP": "110/119", "KR": "112/119", "CN": "110/120",
        "HK": "999", "IN": "112", "LK": "119/1990", "MV": "119/102", "AU": "000", "NZ": "111", "IL": "100/101",
    ]

    private static let tips: [String: Tip] = [
        "JP": .none, "KR": .none, "CN": .none, "SG": .none, "AU": .none, "NZ": .none, "IS": .none, "DK": .none,
        "US": .twenty, "CA": .twenty,
        "GB": .ten, "IE": .ten, "TR": .ten, "MX": .ten, "AR": .ten, "BR": .ten, "CL": .ten, "CO": .ten, "PE": .ten, "UY": .ten,
        "AE": .ten, "QA": .ten, "EG": .ten, "MA": .ten, "ZA": .ten, "KE": .ten, "IL": .ten, "LK": .ten, "PH": .ten,
        "PL": .ten, "CZ": .ten, "HU": .ten, "IN": .ten,
    ]

    static func emergencyText(_ code: String) -> String? {
        guard let raw = emergency[code.uppercased()] else { return nil }
        let parts = raw.split(separator: "/").map(String.init)
        return parts.count == 2 ? String(localized: "Polizei \(parts[0]) · Ambulanz \(parts[1])") : raw
    }

    static func tip(_ code: String) -> Tip? {
        data[code.uppercased()] == nil ? nil : (tips[code.uppercased()] ?? .round)
    }

    static func offset(minutes: Int) -> String {
        if minutes == 0 { return String(localized: "keine") }
        let hours = abs(Double(minutes)) / 60
        return (minutes > 0 ? "+" : "−") + hours.formatted(.number.precision(.fractionLength(0...2))) + " h"
    }

    static func name(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }
}

// MARK: - Weather during a stay

extension Weather {
    struct Stay: Codable {
        struct Day: Identifiable, Codable {
            let date: Date
            let low: Double
            let high: Double
            /// Chance of rain that day in percent
            let rain: Int
            let symbol: String
            var id: Date { date }
        }
        let low: Double
        let high: Double
        let rainChance: Int?
        let symbol: String
        /// Day by day, for the days of the stay the forecast reaches
        var days: [Day] = []

        /// Days on which rain is more likely than not
        var rainyDays: Int { days.filter { $0.rain >= 50 }.count }

        /// What it means for packing, in a few words.
        var summary: String {
            var parts = [String(localized: "\(Fmt.degrees(low)) bis \(Fmt.degrees(high)) Grad")]
            if !days.isEmpty {
                parts.append(rainyDays == 0 ? String(localized: "kaum Regen") : String(localized: "Regen an \(rainyDays) von \(days.count) Tagen"))
            }
            return parts.joined(separator: " · ")
        }
    }

    @MainActor private static var places: [String: CLLocationCoordinate2D] = [:]

    /// Forecast for the days of a stay that are within reach (Open-Meteo, about two weeks ahead).
    @MainActor
    static func stay(_ b: TravelBooking) async -> Stay? {
        let now = Date()
        let from = max(b.startDay, Calendar.current.startOfDay(for: now))
        let to = min(b.endDay, now.addingTimeInterval(14 * 86400))
        let query = b.city.isEmpty ? b.address : b.city
        guard to >= from, !query.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let key = "\(query)|\(f.string(from: from))|\(f.string(from: to))"
        // a forecast of the last three hours is good enough; where a city lies does not change at all
        if let kept: Stay = Kept.get("weather", key, maxAge: 3 * 3600) { return kept }
        var place = places[query]
        if place == nil, let known: [Double] = Kept.get("cities", query, maxAge: 365 * 86400), known.count == 2 {
            place = CLLocationCoordinate2D(latitude: known[0], longitude: known[1])
            places[query] = place
        }
        if place == nil {
            place = try? await CLGeocoder().geocodeAddressString(query).first?.location?.coordinate
            places[query] = place
            if let place { Kept.set("cities", query, [place.latitude, place.longitude]) }
        }
        guard let place, CLLocationCoordinate2DIsValid(place) else { return nil }
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "start_date", value: f.string(from: from)),
            URLQueryItem(name: "end_date", value: f.string(from: to)),
        ]
        guard let url = c.url, let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let daily = json["daily"] as? [String: Any] else { return nil }
        let highs = (daily["temperature_2m_max"] as? [Any] ?? []).compactMap { $0 as? Double }
        let lows = (daily["temperature_2m_min"] as? [Any] ?? []).compactMap { $0 as? Double }
        guard let high = highs.max(), let low = lows.min() else { return nil }
        let rain = (daily["precipitation_probability_max"] as? [Any] ?? []).compactMap { $0 as? Int }.max()
        let codes = (daily["weather_code"] as? [Any] ?? []).compactMap { $0 as? Int }
        // the most common weather of the stay
        let code = Dictionary(grouping: codes, by: { $0 }).max { $0.value.count < $1.value.count }?.key ?? 0
        var result = Stay(low: low, high: high, rainChance: rain,
                          symbol: Forecast(temperature: high, precipitationChance: rain, code: code).symbol)
        let dates = (daily["time"] as? [String] ?? []).map { f.date(from: $0) }
        let rains = (daily["precipitation_probability_max"] as? [Any] ?? []).map { $0 as? Int ?? 0 }
        if dates.count == highs.count, lows.count == highs.count, codes.count == highs.count, rains.count == highs.count {
            result.days = dates.indices.compactMap { i in
                dates[i].map { Stay.Day(date: $0, low: lows[i], high: highs[i], rain: rains[i],
                                        symbol: Forecast(temperature: highs[i], precipitationChance: rains[i], code: codes[i]).symbol) }
            }
        }
        Kept.set("weather", key, result)
        return result
    }
}

// MARK: - Files for sharing

/// A second share must never replace the first one while the share sheet is still reading it.
enum TripExport {
    static func url(title: String, suffix: String) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        let invalid = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:\\"))
        let clean = title.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var name = ""
        for character in clean {
            guard name.utf8.count + String(character).utf8.count <= 200 else { break }
            name.append(character)
        }
        return folder.appendingPathComponent(name.isEmpty ? "Awaymate" : name).appendingPathExtension(suffix)
    }
}

/// A trip as a calendar file (.ics) that every calendar app can open, also without Awaymate.
struct TripCalendarFile: Transferable {
    let name: String
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .calendarEvent) { file in
            let url = try TripExport.url(title: file.name, suffix: "ics")
            try Data(file.text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            return SentTransferredFile(url)
        }
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n").replacingOccurrences(of: "\n", with: "\\n")
    }

    static func make(trip: Trip, flights: [Flight], bookings: [TravelBooking]) -> TripCalendarFile {
        let utc = TimeZone(identifier: "UTC")!
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = utc
        stamp.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let dayFormat = DateFormatter()
        dayFormat.locale = Locale(identifier: "en_US_POSIX")
        dayFormat.timeZone = .current
        dayFormat.dateFormat = "yyyyMMdd"
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Awaymate//Trip//EN", "CALSCALE:GREGORIAN"]
        let now = stamp.string(from: Date())
        for f in flights where f.normalizedStatus != .canceled {
            guard let dep = f.departure.best ?? f.departure.scheduled, let arr = f.arrival.best ?? f.arrival.scheduled, arr > dep else { continue }
            let note = String(localized: "Abflug \(Fmt.time(dep, f.departure.tz)) (\(f.departure.displayCity)), Ankunft \(Fmt.time(arr, f.arrival.tz)) (\(f.arrival.displayCity)) – Ortszeiten")
            lines += ["BEGIN:VEVENT", "UID:\(f.id.uuidString)@awaymate", "DTSTAMP:\(now)",
                      "DTSTART:\(stamp.string(from: dep))", "DTEND:\(stamp.string(from: arr))",
                      "SUMMARY:" + escape("✈️ \(f.number) \(f.departure.code) → \(f.arrival.code)"),
                      "LOCATION:" + escape(f.departure.name ?? f.departure.code),
                      "DESCRIPTION:" + escape(note), "END:VEVENT"]
        }
        for b in bookings where !b.cancelled && b.endDay >= b.startDay {
            // all-day events: the end date is exclusive, so a stay ends on the morning of the check-out day
            let end = b.kind == .hotel && b.endDay > b.startDay ? b.endDay
                : (Calendar.current.date(byAdding: .day, value: 1, to: b.endDay) ?? b.endDay.addingTimeInterval(86400))
            // No booking code in here: the file is handed to family and friends, and the code together with the
            // surname is all a hotel's or an airline's website asks for to change or cancel the booking.
            lines += ["BEGIN:VEVENT", "UID:\(b.id.uuidString)@awaymate", "DTSTAMP:\(now)",
                      "DTSTART;VALUE=DATE:\(dayFormat.string(from: b.startDay))", "DTEND;VALUE=DATE:\(dayFormat.string(from: end))",
                      "SUMMARY:" + escape((b.kind == .hotel ? "🏨 " : "") + b.name),
                      "LOCATION:" + escape(b.address.isEmpty ? b.city : b.address),
                      "DESCRIPTION:" + escape(b.city), "END:VEVENT"]
        }
        lines.append("END:VCALENDAR")
        return TripCalendarFile(name: trip.name, text: lines.joined(separator: "\r\n") + "\r\n")
    }
}
