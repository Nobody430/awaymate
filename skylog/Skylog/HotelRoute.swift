import Foundation
import MapKit
import UserNotifications

/// Links flights with imported hotel bookings: airport → hotel after landing, hotel → airport before departure.
@MainActor
enum HotelRoute {
    static var homeAirport: String { (UserDefaults.standard.string(forKey: "homeAirport") ?? "").uppercased() }

    private static var hotels: [TravelBooking] {
        BookingStore.shared.bookings.filter { $0.kind == .hotel && !$0.cancelled }
    }

    private static func sameCity(_ b: TravelBooking, _ e: FlightEndpoint) -> Bool {
        let c = b.city.lowercased()
        guard !c.isEmpty else { return false }
        return [e.city, e.name].compactMap { $0?.lowercased() }.contains { $0.contains(c) || c.contains($0) }
    }

    /// Landing here and flying on within 24 h = connection, no hotel.
    static func isConnection(after f: Flight, in flights: [Flight]) -> Bool {
        guard let arr = f.arrival.best ?? f.arrival.scheduled else { return false }
        return flights.contains { o in
            o.id != f.id && o.departure.code == f.arrival.code &&
                (o.departure.best ?? o.sortDate) > arr && (o.departure.best ?? o.sortDate) < arr.addingTimeInterval(24 * 3600)
        }
    }

    /// Flying out of here within 24 h after arriving = connection, not leaving from a hotel.
    static func isConnection(before f: Flight, in flights: [Flight]) -> Bool {
        guard let dep = f.departure.best ?? f.departure.scheduled else { return false }
        return flights.contains { o in
            o.id != f.id && o.arrival.code == f.departure.code &&
                (o.arrival.best ?? o.sortDate) < dep && (o.arrival.best ?? o.sortDate) > dep.addingTimeInterval(-24 * 3600)
        }
    }

    /// Hotel you check into after this flight (check-in from the day before until 1 day after landing).
    static func hotel(after f: Flight, flights: [Flight]) -> TravelBooking? {
        guard f.arrival.code != homeAirport, !isConnection(after: f, in: flights),
              let arr = f.arrival.best ?? f.arrival.scheduled else { return nil }
        // Compare calendar days (bookings are stored as dates, not times): the stay must cover the arrival day.
        // A check-in on the next day only counts for late-evening arrivals.
        let day = dayNumber(arr, f.arrival.tz)
        let late = Calendar.current.dateComponents(in: f.arrival.tz, from: arr).hour ?? 0 >= 21
        let cands = hotels.filter {
            let ci = TravelBooking.dayIndex($0.start), co = TravelBooking.dayIndex($0.end)
            return co > day && (ci <= day || (late && ci == day + 1)) && ci >= day - 1
        }
        // prefer the same city, then the check-in closest to the arrival day
        return cands.min { a, b in
            let sa = sameCity(a, f.arrival), sb = sameCity(b, f.arrival)
            if sa != sb { return sa }
            return abs(TravelBooking.dayIndex(a.start) - day) < abs(TravelBooking.dayIndex(b.start) - day)
        }
    }

    /// Days since 1970 of the calendar day `date` falls on in `tz`.
    private static func dayNumber(_ date: Date, _ tz: TimeZone) -> Int {
        Int(floor((date.timeIntervalSince1970 + Double(tz.secondsFromGMT(for: date))) / 86400))
    }

    /// Hotel you leave from for this flight (stay covers the departure day).
    static func hotel(before f: Flight, flights: [Flight]) -> TravelBooking? {
        guard f.departure.code != homeAirport, !isConnection(before: f, in: flights), let dep = f.departure.best ?? f.departure.scheduled else { return nil }
        // Stay must end on the departure day (or the day before, for early-morning flights)
        let day = dayNumber(dep, f.departure.tz)
        let cands = hotels.filter {
            let ci = TravelBooking.dayIndex($0.start), co = TravelBooking.dayIndex($0.end)
            return ci <= day && (co == day || co == day + 1 || co == day - 1) && ci < co
        }
        return cands.min { a, b in
            let sa = sameCity(a, f.departure), sb = sameCity(b, f.departure)
            if sa != sb { return sa }
            return abs(TravelBooking.dayIndex(a.end) - day) < abs(TravelBooking.dayIndex(b.end) - day)
        }
    }

    // MARK: Location

    /// A place that was found once, as it is kept between starts.
    private struct KeptPlace: Codable {
        let lat: Double
        let lon: Double
        let name: String?
        let street: String?
        /// Confirmed by street and house number – good enough to hand to a driver
        let exact: Bool
    }

    /// The stay as far as its place depends on it: a changed name or address is looked up afresh.
    static func placeKey(_ b: TravelBooking) -> String {
        var parts = [b.id.uuidString, b.name, b.address, b.city]
        if let lat = b.lat, let lon = b.lon { parts += [String(lat), String(lon)] }
        return parts.joined(separator: "|")
    }

    private static func kept(_ b: TravelBooking, near: CLLocationCoordinate2D?, exactOnly: Bool) -> MKMapItem? {
        guard let k: KeptPlace = Kept.get("places", placeKey(b), maxAge: 90 * 86400), k.exact || !exactOnly else { return nil }
        let c = CLLocationCoordinate2D(latitude: k.lat, longitude: k.lon)
        if let near, Geo.distanceKm(c, near) >= 150 { return nil }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: c, addressDictionary: k.street.map { ["Street": $0] }))
        item.name = k.name
        return item
    }

    private static func keep(_ item: MKMapItem, for b: TravelBooking, exact: Bool) {
        let c = item.placemark.coordinate
        Kept.set("places", placeKey(b), KeptPlace(lat: c.latitude, lon: c.longitude, name: item.name, street: item.placemark.title, exact: exact))
    }

    /// Where a stay is, for routes and travel times. Asked once and then kept: geocoding at every opening of a trip
    /// is slow and Apple's service stops answering when asked too often.
    static func locate(_ b: TravelBooking, near: CLLocationCoordinate2D?) async -> MKMapItem? {
        if let known = kept(b, near: near, exactOnly: false) { return known }
        let found = await locateFresh(b, near: near)
        // what `exact` confirmed has been kept by it already, as exact
        if let found, kept(b, near: near, exactOnly: false) == nil { keep(found, for: b, exact: false) }
        return found
    }

    private static func locateFresh(_ b: TravelBooking, near: CLLocationCoordinate2D?) async -> MKMapItem? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = [b.name, b.address.isEmpty ? b.city : b.address].filter { !$0.isEmpty }.joined(separator: ", ")
        if let near { request.region = MKCoordinateRegion(center: near, latitudinalMeters: 150_000, longitudinalMeters: 150_000) }
        func plausible(_ i: MKMapItem?) -> MKMapItem? {
            guard let i, let near else { return i }
            let c = i.placemark.coordinate
            // hotel more than 150 km from the airport → wrong city (e.g. stopover)
            return Geo.distanceKm(c, near) < 150 ? i : nil
        }
        // With an address, the address alone decides where the stay is. Searching for the name finds some place
        // that merely sounds like it – a listing title such as "Urban Horizon in Palermo" is not on any map.
        if b.hasPlace {
            if let item = await exact(b, near: near) { return item }
        } else if let item = plausible(try? await MKLocalSearch(request: request).start().mapItems.first) {
            return item         // no address: a guess by name, good for an estimate, never for ordering a ride
        }
        guard !b.address.isEmpty else { return nil }
        request.naturalLanguageQuery = streetAddress(b)       // an estimate only – `exact` did not confirm it
        return plausible(try? await MKLocalSearch(request: request).start().mapItems.first)
    }

    /// The address as a map understands it: without flat, floor or unit ("Depto 808"), with the city.
    static func streetAddress(_ b: TravelBooking) -> String {
        // A part is a unit only when the word is followed by a space, a dot or the like, or directly by a digit
        // ("Piso 3", "Apt. 5B", "apt5", "#4"). A place that merely begins with such a word – Stockholm, Interlaken,
        // Norway, Offenbach, the town of Apt – is part of the address and must stay.
        let unit = #/^(?:(?:depto|dpto|dto|departamento|piso|apt|apto|apartment|apartamento|appartement|unit|suite|floor|etage|stock|wohnung|interno|int|oficina|of|room|zimmer|nr|no)(?:[\s.:#º°]+[\w-]*|\d[\w-]*)|#\s*[\w-]+)$/#.ignoresCase()
        var parts = b.address.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.wholeMatch(of: unit) == nil }
        if !b.city.isEmpty, !parts.contains(where: { $0.localizedCaseInsensitiveContains(b.city) }) { parts.append(b.city) }
        return parts.joined(separator: ", ")
    }

    /// Where the stay's address is – only when the map found that very street and house number. Anything less
    /// certain is nil: this is what a driver gets as the destination.
    static func exact(_ b: TravelBooking, near: CLLocationCoordinate2D?) async -> MKMapItem? {
        if b.lat == nil, let known = kept(b, near: near, exactOnly: true) { return known }
        let found = await exactFresh(b, near: near)
        if let found, b.lat == nil { keep(found, for: b, exact: true) }
        return found
    }

    private static func exactFresh(_ b: TravelBooking, near: CLLocationCoordinate2D?) async -> MKMapItem? {
        if let lat = b.lat, let lon = b.lon {            // logged on the spot: the position itself
            let position = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            guard CLLocationCoordinate2DIsValid(position) else { return nil }
            let item = MKMapItem(placemark: MKPlacemark(coordinate: position))
            item.name = b.name
            return item
        }
        guard let first = b.address.split(separator: ",").first.map(String.init) else { return nil }
        func plain(_ t: String) -> String { t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased() }
        let words = plain(first).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard let number = words.first(where: { $0.first?.isNumber == true }),
              let street = words.filter({ $0.first?.isLetter == true }).max(by: { $0.count < $1.count }), street.count >= 3 else { return nil }
        let region = near.map { CLCircularRegion(center: $0, radius: 150_000, identifier: "near") }
        guard let found = try? await CLGeocoder().geocodeAddressString(streetAddress(b), in: region) else { return nil }
        for p in found {
            guard let loc = p.location, let t = p.thoroughfare, let n = p.subThoroughfare,
                  plain(t).contains(street), plain(n).split(whereSeparator: { !$0.isNumber && !$0.isLetter }).map(String.init).contains(number) else { continue }
            if let near, Geo.distanceKm(loc.coordinate, near) >= 150 { continue }
            return MKMapItem(placemark: MKPlacemark(placemark: p))
        }
        return nil
    }

    struct Times: Equatable, Codable {
        var car: TimeInterval?
        var transit: TimeInterval?
        var walk: TimeInterval?
        var distanceKm: Double?
    }

    static func times(from a: MKMapItem, to b: MKMapItem, departAt: Date? = nil, arriveBy: Date? = nil) async -> Times {
        @Sendable func eta(_ type: MKDirectionsTransportType) async -> MKDirections.ETAResponse? {
            let r = MKDirections.Request()
            r.source = a
            r.destination = b
            r.transportType = type
            if let arriveBy { r.arrivalDate = arriveBy } else if let departAt, departAt > Date() { r.departureDate = departAt }
            return try? await MKDirections(request: r).calculateETA()
        }
        async let car = eta(.automobile)
        async let transit = eta(.transit)
        let c = await car, t = await transit
        var times = Times(car: c?.expectedTravelTime, transit: t?.expectedTravelTime,
                          distanceKm: (c?.distance ?? t?.distance).map { $0 / 1000 })
        if let d = times.distanceKm, d < 3 { times.walk = (await eta(.walking))?.expectedTravelTime }
        return times
    }

    static func airportItem(_ e: FlightEndpoint) -> MKMapItem? {
        guard let c = e.coordinate else { return nil }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: c))
        item.name = e.name ?? String(localized: "\(e.code) Flughafen")
        return item
    }

    static func googleURL(from: CLLocationCoordinate2D, to: String, mode: String = "transit") -> URL? {
        var c = URLComponents(string: "https://www.google.com/maps/dir/")!
        c.queryItems = [URLQueryItem(name: "api", value: "1"),
                        URLQueryItem(name: "origin", value: "\(from.latitude),\(from.longitude)"),
                        URLQueryItem(name: "destination", value: to),
                        URLQueryItem(name: "travelmode", value: mode)]
        return c.url
    }

    static func googleURL(fromQuery: String, to: CLLocationCoordinate2D, mode: String = "transit") -> URL? {
        var c = URLComponents(string: "https://www.google.com/maps/dir/")!
        c.queryItems = [URLQueryItem(name: "api", value: "1"),
                        URLQueryItem(name: "origin", value: fromQuery),
                        URLQueryItem(name: "destination", value: "\(to.latitude),\(to.longitude)"),
                        URLQueryItem(name: "travelmode", value: mode)]
        return c.url
    }

    // MARK: Reminders

    private static var replanning: Task<Void, Never>?

    /// Plans "on to the stay" and "time to leave" afresh for every coming flight – after a stay was added, changed
    /// or deleted, so no reminder names a stay that is gone.
    static func replan() {
        replanning?.cancel()
        replanning = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let flights = FlightStore.shared.flights
            for f in flights where !f.isPast { scheduleReminders(for: f, flights: flights) }
        }
    }

    /// "Weiter zum Hotel" shortly after landing, "Zum Flughafen aufbrechen" on departure day.
    static func scheduleReminders(for f: Flight, flights: [Flight]) {
        let center = UNUserNotificationCenter.current()
        let ids = ["\(f.id)-hotel-in", "\(f.id)-hotel-out"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard Settings.reminders, !f.isPast, !f.normalizedStatus.isFinal else { return }
        if let h = hotel(after: f, flights: flights), let arr = f.arrival.best {
            schedule(ids[0], at: arr.addingTimeInterval(25 * 60), title: String(localized: "Weiter zu \(h.name)"),
                     body: String(localized: "Tippe in Awaymate auf \(f.number) für den Weg vom Flughafen zum Hotel."))
        }
        if let h = hotel(before: f, flights: flights), let dep = f.departure.best {
            if let travel = knownTravel(for: f, from: h), let leave = leaveTime(f, travel: travel) {
                // the way is known: remind 20 minutes before it is time to go
                schedule(ids[1], at: leave.addingTimeInterval(-20 * 60), title: String(localized: "\(f.number): In 20 Min. los zum Flughafen"),
                         body: String(localized: "Spätestens um \(Fmt.time(leave, f.departure.tz)) bei \(h.name) aufbrechen (\(Fmt.duration(Int(travel / 60))) bis \(f.departure.code))."))
            } else {
                let leave = dep.addingTimeInterval(-Double(AirportBuffer.minutes(for: f) + 60) * 60)
                schedule(ids[1], at: leave.addingTimeInterval(-30 * 60), title: String(localized: "\(f.number): Bald zum Flughafen"),
                         body: String(localized: "Von \(h.name) zum Flughafen \(f.departure.code) – in Awaymate siehst du, wann du los musst."))
            }
        }
    }

    // MARK: When to leave

    /// Travel time from the stay to the airport per flight, known once the way has been looked up.
    private static var travelToAirport: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "travelToAirport") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "travelToAirport") }
    }

    /// The stay each of those times was measured from, per flight (see placeKey). Kept beside the times, so what an
    /// older version stored can still be read.
    private static var travelMeasuredFrom: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "travelToAirportFrom") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "travelToAirportFrom") }
    }

    /// The stored travel time to the airport – only when it was measured from this stay as it is now. After the stay
    /// was replaced, or moved to another address, the old time says nothing about the new way.
    private static func knownTravel(for f: Flight, from h: TravelBooking) -> Double? {
        let key = f.id.uuidString
        guard let travel = travelToAirport[key] else { return nil }
        // a time an older version stored has no stay beside it: it is taken as it is until the way is looked up again
        if let from = travelMeasuredFrom[key], from != placeKey(h) { return nil }
        return travel
    }

    /// Latest moment to leave: at the airport with the chosen buffer, plus 10 minutes in reserve.
    static func leaveTime(_ f: Flight, travel: TimeInterval) -> Date? {
        f.departure.best.map { $0.addingTimeInterval(-Double(AirportBuffer.minutes(for: f)) * 60 - travel - 10 * 60) }
    }

    /// Remembers how long the way to the airport takes and sets the reminder to the exact time.
    static func noteTravel(_ travel: TimeInterval, for f: Flight, flights: [Flight]) {
        var all = travelToAirport
        var origins = travelMeasuredFrom
        let key = f.id.uuidString
        // the stay the reminder will name; empty when there is none, so a stay added later does not inherit the time
        let origin = hotel(before: f, flights: flights).map { placeKey($0) } ?? ""
        guard abs((all[key] ?? 0) - travel) > 120 || origins[key] != origin else { return }
        if all.count > 60 { all = [:]; origins = [:] }
        all[key] = travel
        origins[key] = origin
        travelToAirport = all
        travelMeasuredFrom = origins
        scheduleReminders(for: f, flights: flights)
    }

    private static func schedule(_ id: String, at date: Date, title: String, body: String) {
        let interval = date.timeIntervalSinceNow
        guard interval > 60 else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: id, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)))
    }
}
