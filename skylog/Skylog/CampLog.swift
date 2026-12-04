import SwiftUI
import MapKit
import CoreLocation

/// Where a night in the camper was spent.
enum CampKind: String, CaseIterable, Identifiable {
    case site, pitch, wild
    var id: String { rawValue }
    var label: String {
        switch self {
        case .site: String(localized: "Campingplatz")
        case .pitch: String(localized: "Stellplatz")
        case .wild: String(localized: "Frei stehen")
        }
    }
}

/// Asks once for the phone's position.
@MainActor
final class OneShotLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation?, Never>?

    func current() async -> CLLocation? {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted { return nil }
        return await withCheckedContinuation { continuation in
            waiting = continuation
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { manager.requestLocation() }
        }
    }

    private func finish(_ location: CLLocation?) {
        waiting?.resume(returning: location)
        waiting = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.waiting != nil else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways: self.manager.requestLocation()
            case .denied, .restricted: self.finish(nil)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.finish(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}

/// The diary of nights on the road: one entry per place, extended while one stays.
@MainActor
enum CampLog {
    private static var entries: [TravelBooking] {
        BookingStore.shared.bookings.filter { $0.camp != nil && !$0.cancelled }.sorted { $0.start < $1.start }
    }

    /// Today's calendar day here, in the form bookings are stored in (see TravelBooking.stored)
    private static var today: Date { TravelBooking.stored(day: Date()) }
    private static func nextDay(_ day: Date) -> Date { day.addingTimeInterval(86400) }

    /// The entry after which the trip was ended by hand: the next night begins a new trip.
    private static var endedAfter: String? {
        get { UserDefaults.standard.string(forKey: "campEndedAfter") }
        set { UserDefaults.standard.set(newValue, forKey: "campEndedAfter") }
    }

    /// Where camper trips usually start from (home), remembered from the last time it was entered.
    static var home: String {
        get { UserDefaults.standard.string(forKey: "campHome") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "campHome") }
    }

    /// The next night logged is the first of a trip: there is no place before it to measure the drive from.
    static var startsTrip: Bool { !running }

    /// The drive between two points as the map routes it – an estimate, without detours on the way.
    private static func drive(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> (km: Double, minutes: Int)? {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        request.transportType = .automobile
        guard let route = try? await MKDirections(request: request).calculate().routes.first else { return nil }
        return (route.distance / 1000, Int(route.expectedTravelTime / 60))
    }

    /// A camper trip is under way: the last logged night is last night or tonight, and it was not ended.
    static var running: Bool {
        guard let last = entries.last else { return false }
        return TravelBooking.dayIndex(last.end) >= TravelBooking.dayIndex(today) && endedAfter != last.id.uuidString
    }

    /// Ends the camper trip with the last logged night. Whatever is logged next starts a new trip.
    static func end() {
        guard var last = entries.last else { return }
        // a stay booked past today ends today – unless tonight was just logged
        if TravelBooking.dayIndex(last.end) > TravelBooking.dayIndex(nextDay(today)) { last.end = nextDay(today); BookingStore.shared.store(last) }
        let store = TripStore.shared
        // (a trip's days and a stay's days are calendar days, counted alike)
        let from = TravelBooking.dayIndex(last.start), until = TravelBooking.dayIndex(last.end)
        if var trip = store.trips.first(where: { $0.firstDay <= until && $0.lastDay >= from }), trip.lastDay > until {
            // Only a trip that is nothing but the camper tour ends with its last night. A planned trip the camper is
            // one part of goes on: with a flight on a later day, or a stay that lasts longer, it keeps its end.
            let laterFlight = store.flights(for: trip, in: FlightStore.shared).contains { $0.departureDay > until }
            let laterStay = BookingStore.shared.bookings(for: trip).contains { !$0.cancelled && TravelBooking.dayIndex($0.end) > until }
            if !laterFlight && !laterStay {
                trip.end = TripDay.stored(until)
                store.upsert(trip)
            }
        }
        endedAfter = last.id.uuidString
    }

    /// The entry of last night, when the phone is still at that place (within 300 m): the stay just goes on.
    static func ongoing(at location: CLLocation) -> TravelBooking? {
        guard let last = entries.last, let lat = last.lat, let lon = last.lon,
              TravelBooking.dayIndex(last.end) >= TravelBooking.dayIndex(today),
              location.distance(from: CLLocation(latitude: lat, longitude: lon)) < 300 else { return nil }
        return last
    }

    /// Logs tonight at this position. Returns the stored entry.
    @discardableResult
    static func log(at location: CLLocation, name: String, city: String, country: String?, kind: CampKind, note: String,
                    startedFrom: String = "") async -> TravelBooking {
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if var same = ongoing(at: location) {
            // one more night at the same place
            if TravelBooking.dayIndex(same.end) <= TravelBooking.dayIndex(today) { same.end = nextDay(today) }
            same.camp = kind.rawValue
            if !cleanNote.isEmpty { same.note = cleanNote }
            BookingStore.shared.store(same)
            coverByTrip(same)
            return same
        }
        let before = entries.last
        let fresh = before != nil && endedAfter == before?.id.uuidString
        let first = startsTrip          // asked before the new night is stored
        var entry = TravelBooking(kind: .hotel, name: name, city: city, start: today, end: nextDay(today))
        entry.camp = kind.rawValue
        entry.lat = location.coordinate.latitude
        entry.lon = location.coordinate.longitude
        entry.country = country
        entry.note = cleanNote.isEmpty ? nil : cleanNote
        BookingStore.shared.store(entry)
        coverByTrip(entry, fresh: fresh)
        // the drive here: from the place before, or – for the first night of a trip – from where the trip started
        var origin: CLLocationCoordinate2D?
        if !first, let before, let lat = before.lat, let lon = before.lon {
            origin = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        } else {
            let start = startedFrom.trimmingCharacters(in: .whitespacesAndNewlines)
            if !start.isEmpty {
                home = start
                origin = try? await CLGeocoder().geocodeAddressString(start).first?.location?.coordinate
            }
        }
        if let origin, let way = await drive(from: origin, to: location.coordinate) {
            entry.driveKm = way.km
            entry.driveMinutes = way.minutes
            BookingStore.shared.store(entry)
        }
        return entry
    }

    /// Nights on the road belong to a trip: the one that covers today is stretched, otherwise a new one begins.
    private static func coverByTrip(_ entry: TravelBooking, fresh: Bool = false) {
        let store = TripStore.shared
        // (a trip's days and a stay's days are calendar days, counted alike)
        let day = TravelBooking.dayIndex(entry.start), end = TravelBooking.dayIndex(entry.end)
        if !fresh, var trip = store.trips.first(where: { $0.firstDay <= day + 1 && $0.lastDay >= day - 1 }) {
            guard trip.lastDay < end else { return }
            trip.end = TripDay.stored(end)
            store.upsert(trip)
        } else {
            store.upsert(Trip(name: String(localized: "Unterwegs \(entry.startDay.formatted(.dateTime.month(.wide).year()))"),
                              start: TripDay.stored(day), end: TripDay.stored(end)))
        }
    }
}

/// "Heute Nacht hier": one tap logs where the night is spent.
struct CampNightView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var locator = OneShotLocation()
    @State private var location: CLLocation?
    @State private var failed = false
    @State private var name = ""
    @State private var city = ""
    @State private var country: String?
    @State private var kind = CampKind.site
    @State private var note = ""
    @State private var staying: TravelBooking?
    @State private var saving = false
    @State private var startedFrom = CampLog.home
    private let firstNight = CampLog.startsTrip

    var body: some View {
        NavigationStack {
            Form {
                if failed {
                    Section {
                        Label("Der Standort ist nicht verfügbar. Erlaube ihn in den iPhone-Einstellungen unter Awaymate → Standort.", systemImage: "location.slash")
                            .foregroundStyle(.orange)
                    }
                } else if location == nil {
                    Section { HStack { ProgressView(); Text("Standort wird bestimmt …").foregroundStyle(.secondary) } }
                } else {
                    if let staying {
                        Section {
                            Label("Du bist noch am selben Platz wie letzte Nacht (\(staying.name)). Der Aufenthalt wird um eine Nacht verlängert.", systemImage: "moon.zzz")
                        }
                    } else {
                        Section("Wo") {
                            TextField("Name des Platzes", text: $name)
                            TextField("Ort", text: $city)
                        }
                    }
                    if firstNight, staying == nil {
                        Section {
                            TextField("Ort, an dem ihr losgefahren seid", text: $startedFrom)
                        } header: {
                            Text("Start der Reise")
                        } footer: {
                            Text("Damit die erste Etappe mitzählt. Die App merkt sich den Ort für die nächste Reise.")
                        }
                    }
                    Section("Art des Platzes") {
                        Picker("Art des Platzes", selection: $kind) {
                            ForEach(CampKind.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Section {
                        TextField("Notiz (z. B. ruhig, Wasser, Preis)", text: $note, axis: .vertical)
                    } footer: {
                        Text("Der Platz kommt in deine Reise und in die Statistik. Die Fahrstrecke vom letzten Platz wird über die Karte geschätzt.")
                    }
                }
            }
            .navigationTitle("Heute Nacht hier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Eintragen") {
                        guard let location else { return }
                        saving = true
                        Task {
                            let title = name.trimmingCharacters(in: .whitespaces).isEmpty ? kind.label : name
                            await CampLog.log(at: location, name: title, city: city, country: country, kind: kind, note: note,
                                              startedFrom: firstNight ? startedFrom : "")
                            dismiss()
                        }
                    }
                    .disabled(location == nil || saving)
                }
            }
            .task { await locate() }
        }
    }

    private func locate() async {
        guard let found = await locator.current() else { failed = true; return }
        if let same = CampLog.ongoing(at: found) {
            staying = same
            kind = CampKind(rawValue: same.camp ?? "") ?? .site
        }
        if let place = try? await CLGeocoder().reverseGeocodeLocation(found).first {
            city = place.locality ?? place.subAdministrativeArea ?? place.administrativeArea ?? ""
            country = place.isoCountryCode
            // a named place (a campsite) keeps its name; a bare street or field is named after the town
            let known = place.areasOfInterest?.first
            name = known ?? ""
        }
        location = found
    }
}
