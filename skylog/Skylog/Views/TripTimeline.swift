import SwiftUI
import MapKit
import UserNotifications

/// One entry of a trip – a flight or a booking – in the order they happen: flight, hotel, flight, hotel …
enum TripStep: Identifiable {
    case flight(Flight)
    case booking(TravelBooking)

    var id: UUID {
        switch self {
        case .flight(let f): f.id
        case .booking(let b): b.id
        }
    }

    private static func day(_ date: Date, _ tz: TimeZone) -> Int {
        Int(floor((date.timeIntervalSince1970 + Double(tz.secondsFromGMT(for: date))) / 86400))
    }

    static func timeline(flights: [Flight], bookings: [TravelBooking]) -> [TripStep] {
        var rows: [(at: Date, rank: Int, step: TripStep)] = flights.map {
            (at: $0.departure.best ?? $0.sortDate, rank: 0, step: TripStep.flight($0))
        }
        for b in bookings {
            var at = b.startDay
            if b.kind == .hotel {
                // A stay follows the last flight that lands on the check-in day (or shortly after midnight the next day).
                let checkIn = TravelBooking.dayIndex(b.start)
                let landings = flights.compactMap { f -> Date? in
                    guard let arr = f.arrival.best ?? f.arrival.scheduled else { return nil }
                    let d = day(arr, f.arrival.tz)
                    let hour = Calendar.current.dateComponents(in: f.arrival.tz, from: arr).hour ?? 12
                    return d == checkIn || (d == checkIn + 1 && hour < 6) ? arr : nil
                }
                at = landings.max()?.addingTimeInterval(60)
                    ?? Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: b.startDay) ?? b.startDay
            }
            rows.append((at: at, rank: 1, step: TripStep.booking(b)))
        }
        return rows.sorted { $0.at != $1.at ? $0.at < $1.at : $0.rank < $1.rank }.map { $0.step }
    }
}

/// The way between two stops of a trip: airport → hotel, hotel → hotel, hotel → airport.
struct TripLeg: Identifiable {
    enum Place {
        case airport(FlightEndpoint)
        case stay(TravelBooking)
    }

    let from: Place
    let to: Place
    /// Where to look for the hotel (the airport of the same stop)
    let near: CLLocationCoordinate2D?
    var departAt: Date? = nil
    var arriveBy: Date? = nil
    /// The flight you leave for (way from a stay to the airport)
    var flight: Flight? = nil
    /// A rental car is booked for that day: the way is driven oneself, not by taxi
    var rental = false

    /// Already driven: into a stay that began before today, or to a flight that has left.
    var isBehind: Bool {
        switch to {
        case .stay(let b): return b.startDay < Calendar.current.startOfDay(for: Date())
        case .airport: return (flight?.departure.best).map { $0 < Date() } ?? false
        }
    }

    /// The stay this way leads to has no address: where it lies is only guessed from its name.
    var guessed: Bool {
        if case .stay(let b) = to { return !b.hasPlace }
        return false
    }

    private static func key(_ p: Place) -> String {
        switch p {
        case .airport(let e): "A:" + e.code
        case .stay(let b): "S:" + b.id.uuidString
        }
    }

    var id: String { Self.key(from) + ">" + Self.key(to) }

    var title: String {
        switch (from, to) {
        case (.airport(let e), .stay): String(localized: "Vom Flughafen \(e.code) zum Hotel")
        case (.stay, .airport(let e)): String(localized: "Vom Hotel zum Flughafen \(e.code)")
        default: String(localized: "Weiter zur nächsten Unterkunft")
        }
    }
}

extension TripStep {
    /// Behind us: a flight that has landed, a stay checked out before today.
    var isOver: Bool {
        switch self {
        case .flight(let f): (f.arrival.best ?? f.departure.best).map { $0 < Date() } ?? false
        case .booking(let b): b.endDay < Calendar.current.startOfDay(for: Date())
        }
    }
}

enum TripRow: Identifiable {
    case step(TripStep)
    case leg(TripLeg)

    var id: String {
        switch self {
        case .step(let s): s.id.uuidString
        case .leg(let l): l.id
        }
    }

    /// A way that is already driven. Its stop may still be shown (a stay one is in), the way there no longer.
    var isDrivenLeg: Bool {
        if case .leg(let l) = self { return l.isBehind }
        return false
    }

    /// How many rows from the top are already behind us; a way belongs to the stop it leads to.
    static func pastCount(_ rows: [TripRow]) -> Int {
        var count = 0
        for (i, row) in rows.enumerated() {
            var over = false
            switch row {
            case .step(let s): over = s.isOver
            case .leg:
                for later in rows[(i + 1)...] {
                    if case .step(let s) = later { over = s.isOver; break }
                }
            }
            if !over { break }
            count += 1
        }
        return count
    }

    /// Puts the way from the last stop in front of every hotel and of every flight that starts from a hotel.
    static func rows(_ steps: [TripStep]) -> [TripRow] {
        var rows: [TripRow] = []
        var last: TripLeg.Place?
        var lastArrival: (coordinate: CLLocationCoordinate2D?, time: Date?)?
        let cars = steps.compactMap { step -> TravelBooking? in
            if case .booking(let b) = step, b.kind == .car, !b.cancelled { return b }
            return nil
        }
        // a rental car covers that day (the day it is picked up and the day it goes back included)
        func rented(_ date: Date?) -> Bool {
            guard let date else { return false }
            let day = Calendar.current.startOfDay(for: date)
            return cars.contains { Calendar.current.startOfDay(for: $0.startDay) <= day && day <= $0.endDay }
        }
        for step in steps {
            switch step {
            case .flight(let f):
                if case .stay? = last, let from = last {
                    let buffer = Double(AirportBuffer.minutes(for: f)) * 60
                    rows.append(.leg(TripLeg(from: from, to: .airport(f.departure), near: f.departure.coordinate,
                                             arriveBy: f.departure.best.map { $0.addingTimeInterval(-buffer) }, flight: f,
                                             rental: rented(f.departure.best))))
                }
                last = .airport(f.arrival)
                lastArrival = (f.arrival.coordinate, f.arrival.best)
            case .booking(let b):
                guard b.kind == .hotel, !b.cancelled else { break }
                if let from = last {
                    var leg = TripLeg(from: from, to: .stay(b), near: lastArrival?.coordinate)
                    if case .airport = from { leg.departAt = lastArrival?.time?.addingTimeInterval(30 * 60) }
                    leg.rental = rented(b.startDay)
                    rows.append(.leg(leg))
                }
                last = .stay(b)
            }
            rows.append(.step(step))
        }
        return rows
    }
}

/// A booking drawn like the flight cards.
struct StayCard: View {
    let booking: TravelBooking
    @State private var weather: Weather.Stay?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: booking.symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Theme.accent.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(booking.name).font(.headline).lineLimit(2)
                Text(line).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                if !booking.bookingReference.isEmpty {
                    Text("Buchungscode: \(booking.bookingReference)").font(.caption).foregroundStyle(.secondary)
                }
                if booking.accessSealed != nil {
                    Label("Neuer Zugangshinweis – antippen und prüfen", systemImage: "key.fill").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                }
                if let km = booking.driveKm {
                    Label(String(localized: "\(Fmt.km(km)) Fahrt hierher"), systemImage: "road.lanes").font(.caption).foregroundStyle(.secondary)
                }
                if let note = booking.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
                if let w = weather {
                    // what to expect there, in words – and day by day, so one sees which days are the wet or cold ones
                    Label(w.summary, systemImage: w.symbol).font(.caption).foregroundStyle(.secondary)
                    if w.days.count > 1 {
                        HStack(spacing: 0) {
                            ForEach(w.days.prefix(7)) { day in
                                VStack(spacing: 2) {
                                    Text(day.date.formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(.tertiary)
                                    Image(systemName: day.symbol).font(.caption).foregroundStyle(day.rain >= 50 ? Theme.accent : Color.secondary)
                                    Text(verbatim: "\(Fmt.degrees(day.high))°").font(.caption2.weight(.medium))
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .task(id: booking) {
            weather = nil
            guard booking.kind == .hotel, !booking.cancelled else { return }
            let forecast = await Weather.stay(booking)
            if !Task.isCancelled { weather = forecast }
        }
        .contextMenu {
            if !booking.hasPlace {
                Button {} label: { Label("Uber: Adresse der Unterkunft fehlt", systemImage: "exclamationmark.triangle") }.disabled(true)
            } else {
                Button { Task { await Ride.uber(to: booking) } } label: { Label("Uber von meinem Standort", systemImage: "car.side.fill") }
                ForEach(RideApp.others) { app in
                    Button { app.open(destination: HotelRoute.streetAddress(booking)) } label: {
                        Label("\(app.name) öffnen (Zieladresse kopiert)", systemImage: "car.side")
                    }
                }
            }
            Button { Task { _ = await Ride.to(booking, Ride.route) } } label: { Label("Route von meinem Standort", systemImage: "location") }
            if booking.hasPlace {
                Button { Maps.look([booking.name, booking.address.isEmpty ? booking.city : booking.address]) } label: {
                    Label("In Google Maps ansehen", systemImage: "photo.on.rectangle")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .opacity(booking.cancelled ? 0.5 : 1)
    }

    private var line: String {
        var parts = [booking.city]
        let start = booking.startDay.formatted(.dateTime.day().month(.abbreviated))
        if booking.kind == .hotel || booking.kind == .car {
            parts.append("\(start) – \(booking.endDay.formatted(.dateTime.day().month(.abbreviated)))")
            if booking.kind == .hotel && booking.nights > 0 { parts.append(String(localized: "\(booking.nights) Nächte")) }
        } else {
            parts.append(start)
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Travel times between two stops (Apple Maps), looked up once per leg.
@MainActor
private enum TripLegCache {
    struct Entry {
        let times: HotelRoute.Times
        let from: MKMapItem
        let to: MKMapItem
    }
    static var entries: [String: Entry] = [:]
    static var failed: Set<String> = []
}

struct TripLegRow: View {
    let leg: TripLeg
    @Environment(FlightStore.self) private var flights
    @State private var entry: TripLegCache.Entry?
    /// Both ends as found on the map, also when no travel times could be worked out
    @State private var ends: (from: MKMapItem, to: MKMapItem)?
    @State private var done = false
    /// The way (both places as they were written) the row last looked up
    @State private var loadedKey = ""

    /// Where a ride goes: a stay by its address, an airport by its place on the map.
    private var canRide: Bool {
        switch leg.to {
        case .stay(let b): return !leg.guessed && b.hasPlace
        case .airport(let e): return e.coordinate != nil || ends != nil
        }
    }

    var body: some View {
        Menu {
            if let a = entry?.from ?? ends?.from, let b = entry?.to ?? ends?.to {
                Button { Maps.route(from: a, to: b, mode: .transit) } label: {
                    Label("ÖV-Route öffnen", systemImage: "tram.fill")
                }
                Button { Maps.route(from: a, to: b, mode: .driving) } label: {
                    Label("Auto-Route öffnen", systemImage: "car.fill")
                }
                Divider()
            }
            if leg.guessed {
                // never hand a guessed place to a driver
                Button {} label: { Label("Uber: Adresse der Unterkunft fehlt", systemImage: "exclamationmark.triangle") }.disabled(true)
            } else if canRide {
                Button {
                    switch leg.to {
                    case .stay(let b): Task { await Ride.uber(to: b) }
                    case .airport(let e): if let item = entry?.to ?? ends?.to ?? HotelRoute.airportItem(e) { Ride.uber(to: item) }
                    }
                } label: { Label("Uber von meinem Standort", systemImage: "car.side.fill") }
                ForEach(RideApp.others) { app in
                    Button { app.open(destination: rideAddress) } label: {
                        Label("\(app.name) öffnen (Zieladresse kopiert)", systemImage: "car.side")
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).frame(width: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(leg.title).font(.caption).foregroundStyle(.secondary)
                    if let t = entry?.times {
                        HStack(spacing: 12) {
                            if let v = t.transit { Label(String(localized: "ÖV \(Fmt.duration(Int(v / 60)))"), systemImage: "tram.fill") }
                            if let v = t.car {
                                let time = Fmt.duration(Int(v / 60))
                                Label(leg.rental ? String(localized: "Mietwagen \(time)") : String(localized: "Taxi \(time)"), systemImage: "car.fill")
                            }
                            if let v = t.walk { Label(Fmt.duration(Int(v / 60)), systemImage: "figure.walk") }
                            if let d = t.distanceKm { Text(Fmt.km(d)) }
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    } else if !done {
                        ProgressView().controlSize(.mini)
                    }
                    if let f = leg.flight, !f.isPast, let travel = entry?.times.transit ?? entry?.times.car,
                       let leave = HotelRoute.leaveTime(f, travel: travel) {
                        Text("Los spätestens um \(Fmt.time(leave, f.departure.tz))")
                            .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                }
                Spacer(minLength: 0)
                if entry != nil || ends != nil || canRide {
                    Image(systemName: canRide ? "car.side" : "map").font(.caption).foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .disabled(entry == nil && ends == nil && !canRide)
        .task(id: keptKey) { await load() }
    }

    /// The destination as text for the ride apps that cannot take a place directly.
    private var rideAddress: String {
        switch leg.to {
        case .stay(let b): return HotelRoute.streetAddress(b)
        case .airport(let e):
            if let item = entry?.to ?? ends?.to, !Self.address(item).isEmpty { return Self.address(item) }
            let text = [e.name, e.city].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
            return text.isEmpty ? String(localized: "\(e.code) Flughafen") : text
        }
    }


    private static func address(_ item: MKMapItem) -> String {
        [item.name, item.placemark.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func item(_ place: TripLeg.Place) async -> MKMapItem? {
        switch place {
        case .airport(let e): return HotelRoute.airportItem(e)
        case .stay(let b): return await HotelRoute.locate(b, near: leg.near)
        }
    }

    /// A way that was worked out once, as it is kept between starts.
    private struct KeptLeg: Codable {
        let times: HotelRoute.Times
        let from: [Double]
        let to: [Double]
        let fromName: String?
        let toName: String?
    }

    /// The way as far as its times depend on it: another address on either side is worked out afresh.
    private var keptKey: String {
        func part(_ p: TripLeg.Place) -> String {
            switch p {
            case .airport(let e): return e.code
            case .stay(let b): return HotelRoute.placeKey(b)
            }
        }
        return part(leg.from) + ">" + part(leg.to)
    }

    private func load() async {
        // Looked up per way as it is written, not per pair of ids: after a stay's address was corrected the row kept
        // the times of the old place for the rest of the app's run, and the route buttons led there.
        let key = keptKey
        if key != loadedKey {
            entry = nil
            ends = nil
            done = false
            loadedKey = key
        }
        if let cached = TripLegCache.entries[key] { entry = cached; done = true; return }
        if TripLegCache.failed.contains(key) {
            // no travel times, but the two ends still make a route and a ride
            if let a = await item(leg.from), let b = await item(leg.to), !Task.isCancelled { ends = (a, b) }
            guard !Task.isCancelled else { return }
            done = true
            return
        }
        // travel times change little from week to week: what was worked out in the last two weeks is shown at once
        if let k: KeptLeg = Kept.get("legs", key, maxAge: 14 * 86400), k.from.count == 2, k.to.count == 2 {
            let a = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: k.from[0], longitude: k.from[1])))
            let b = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: k.to[0], longitude: k.to[1])))
            a.name = k.fromName
            b.name = k.toName
            let e = TripLegCache.Entry(times: k.times, from: a, to: b)
            TripLegCache.entries[key] = e
            entry = e
            done = true
            return
        }
        guard let a = await item(leg.from), let b = await item(leg.to) else {
            guard !Task.isCancelled else { return }
            TripLegCache.failed.insert(key)
            done = true
            return
        }
        guard !Task.isCancelled else { return }
        ends = (a, b)
        let times = await HotelRoute.times(from: a, to: b, departAt: leg.departAt, arriveBy: leg.arriveBy)
        guard !Task.isCancelled else { return }
        if times.car != nil || times.transit != nil || times.walk != nil {
            let e = TripLegCache.Entry(times: times, from: a, to: b)
            TripLegCache.entries[key] = e
            entry = e
            Kept.set("legs", key, KeptLeg(times: times, from: [a.placemark.coordinate.latitude, a.placemark.coordinate.longitude],
                                               to: [b.placemark.coordinate.latitude, b.placemark.coordinate.longitude],
                                               fromName: a.name, toName: b.name))
            if let f = leg.flight, !f.isPast, let travel = times.transit ?? times.car {
                HotelRoute.noteTravel(travel, for: f, flights: flights.flights)
            }
        } else {
            TripLegCache.failed.insert(key)
        }
        done = true
    }
}


/// Ride apps without a public link format for a destination: the app is opened and the address is on the clipboard.
struct RideApp: Identifiable {
    let name: String
    let scheme: String
    let web: String
    var id: String { name }

    static let others = [
        RideApp(name: "Bolt", scheme: "bolt://", web: "https://bolt.eu"),
        RideApp(name: "Cabify", scheme: "cabify://", web: "https://cabify.com"),
        RideApp(name: "DiDi", scheme: "didiglobal://", web: "https://web.didiglobal.com"),
        RideApp(name: "inDrive", scheme: "indriver://", web: "https://indrive.com"),
        RideApp(name: "FREE NOW", scheme: "mytaxi://", web: "https://www.free-now.com"),
        RideApp(name: "Lyft", scheme: "lyft://", web: "https://www.lyft.com"),
    ]

    @MainActor
    func open(destination: String) {
        Safe.copyPrivate(destination)
        guard let app = URL(string: scheme) else { return }
        UIApplication.shared.open(app) { ok in
            if !ok, let site = URL(string: web) { UIApplication.shared.open(site) }
        }
    }
}

/// The taxi button: a choice of ride apps. Uber gets the destination filled in (once the map confirmed it); the others
/// open with the address on the clipboard, ready to paste.
struct RideMenu<L: View>: View {
    let uber: () -> Void
    let address: String
    @ViewBuilder let label: () -> L

    var body: some View {
        Menu {
            Button(action: uber) { Label("Uber", systemImage: "car.side.fill") }
            ForEach(RideApp.others) { app in
                Button { app.open(destination: address) } label: {
                    Label("\(app.name) öffnen (Zieladresse kopiert)", systemImage: "car.side")
                }
            }
        } label: { label() }
    }
}

/// An unconfirmed link stays removable even if the server cannot be reached.
struct PendingShare: View {
    @Binding var publishing: Bool

    var body: some View {
        if publishing {
            ProgressView()
        } else {
            Text("Der Server hat den Link noch nicht bestätigt. Er kann beim nächsten Abgleich aktiv werden. Prüfe die Verbindung und die Serverversion.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Link erneut prüfen") {
                publishing = true
                Task {
                    await PushClient.sync()
                    publishing = false
                }
            }
        }
    }
}

/// Public page for the flights and bookings of a trip.
struct TripShareSection: View {
    let trip: Trip
    let calendar: TripCalendarFile
    @State private var store = TripStore.shared
    @State private var publishing = false

    private func createLink() {
        guard var current = store.trips.first(where: { $0.id == trip.id }), current.shareToken == nil,
              TripPublication.hasRoom(for: current, in: store.trips) else { return }
        current.shareToken = PushClient.newShareToken()
        guard store.upsert(current) else { return }
        publishing = true
        Task {
            await PushClient.sync()
            publishing = false
        }
    }

    private func removeLink() {
        guard var current = store.trips.first(where: { $0.id == trip.id }), let token = current.shareToken else { return }
        current.shareToken = nil
        PushClient.revokeShare(token)
        store.upsert(current)
    }

    var body: some View {
        Section {
            if !PushClient.isConfigured {
                if AppMode.nerd {
                    Text("Mit einem eigenen Push-Server (Einstellungen) kannst du einen Live-Link für die ganze Reise teilen.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                if !TripPublication.hasRoom(for: trip, in: store.trips) {
                    Text("Du kannst fünf Reisen gleichzeitig teilen. Entferne zuerst einen anderen Reiselink.")
                        .font(.footnote).foregroundStyle(.orange)
                } else if PushClient.deviceToken == nil {
                    Text("Noch kein Push-Token – Mitteilungen erlauben und App neu öffnen.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    let page = PushClient.tripItems(flights: store.flights(for: trip, in: FlightStore.shared),
                                                    bookings: BookingStore.shared.bookings(for: trip))
                    if page.items.count < page.total {
                        Text("Der Link zeigt nur \(page.items.count) von \(page.total) Stationen. Maximal 60 Stationen und nur Flüge mit Abflugzeit sind möglich.")
                            .font(.footnote).foregroundStyle(.orange)
                        DisclosureGroup("Nicht geteilte Stationen") {
                            ForEach(page.omitted) { step in
                                switch step {
                                case .flight(let f):
                                    Text(verbatim: "\(f.number) · \(f.date) · \(f.departure.code) → \(f.arrival.code)")
                                case .booking(let b):
                                    Text(verbatim: "\(b.name) · \(b.city) · \(b.startDay.formatted(date: .abbreviated, time: .omitted))")
                                }
                            }
                        }
                        .font(.footnote)
                    }
                    if let token = trip.shareToken {
                        if let link = PushClient.tripLink(token, count: page.items.count) {
                            ShareLink(item: link) { Label("Live-Link zur Reise teilen", systemImage: "square.and.arrow.up") }
                        } else {
                            PendingShare(publishing: $publishing)
                        }
                    } else {
                        Button { createLink() } label: { Label("Live-Link für die Reise erstellen", systemImage: "link") }
                    }
                }
                if trip.shareToken != nil {
                    Button("Link entfernen", role: .destructive) { removeLink() }
                }
            }
            ShareLink(item: calendar, preview: SharePreview(trip.name)) {
                Label("Reise als Kalenderdatei teilen", systemImage: "calendar.badge.plus")
            }
        } header: {
            Text("Familie & Freunde")
        } footer: {
            if PushClient.isConfigured {
                Text("Wer den Link hat, sieht den Reisenamen, Flüge, Buchungen mit Namen und Orten sowie den Reiseverlauf. Die Kalenderdatei enthält Flüge und Unterkünfte.")
            } else {
                Text("Die Kalenderdatei enthält Flüge und Unterkünfte zum Eintragen in jeden Kalender.")
            }
        }
    }
}


/// Getting to a place from wherever the traveller is right now.
@MainActor
enum Ride {
    static func address(_ item: MKMapItem) -> String {
        [item.name, item.placemark.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Uber's universal link: opens the app (or the website) with the destination filled in and the pickup at the
    /// phone's own position – a ride is ordered from where you are, not from where the plan says you should be.
    static func uber(to item: MKMapItem, address text: String? = nil) {
        let b = item.placemark.coordinate
        var c = URLComponents(string: "https://m.uber.com/ul/")!
        c.queryItems = [
            URLQueryItem(name: "action", value: "setPickup"),
            URLQueryItem(name: "pickup", value: "my_location"),
            URLQueryItem(name: "dropoff[latitude]", value: "\(b.latitude)"),
            URLQueryItem(name: "dropoff[longitude]", value: "\(b.longitude)"),
            URLQueryItem(name: "dropoff[nickname]", value: text ?? item.name ?? ""),
            URLQueryItem(name: "dropoff[formatted_address]", value: text ?? address(item)),
        ]
        if let url = c.url { UIApplication.shared.open(url) }
    }

    /// Uber to a stay. The destination is only filled in when the map found exactly that street and house number;
    /// otherwise Uber opens without one and the address waits in the clipboard – a wrong place is worse than a paste.
    static func uber(to booking: TravelBooking) async {
        guard booking.hasPlace else { return }
        let text = booking.address.isEmpty ? booking.name : HotelRoute.streetAddress(booking)
        Safe.copyPrivate(text)
        if let item = await HotelRoute.exact(booking, near: nil) {
            // only the outcome: the log is made to be passed on, and where someone stays is nobody's business
            DiagLog.add("uber", "Ziel auf der Karte bestätigt")
            return uber(to: item, address: text)
        }
        DiagLog.add("uber", "Ziel nicht bestätigt – Uber ohne Ziel geöffnet, Adresse kopiert")
        if let url = URL(string: "https://m.uber.com/ul/?action=setPickup&pickup=my_location") { _ = await UIApplication.shared.open(url) }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Zieladresse kopiert")
        content.body = String(localized: "Die Karte hat die Adresse nicht sicher gefunden. Füge sie in Uber als Ziel ein: \(text)")
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "uber-address", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
    }

    /// Looks the stay up and hands it to `action`; false when it could not be found on the map.
    static func to(_ booking: TravelBooking, _ action: @MainActor (MKMapItem) -> Void) async -> Bool {
        guard let item = await HotelRoute.locate(booking, near: nil) else { return false }
        action(item)
        return true
    }

    /// Route in Apple Maps from the phone's position.
    static func route(to item: MKMapItem) {
        Maps.route(to: item)
    }
}
