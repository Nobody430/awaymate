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
        guard !Task.isCancelled, waiting == nil,
              manager.authorizationStatus != .denied, manager.authorizationStatus != .restricted else { return nil }
        let token = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiting = continuation
                requestID = token
                manager.delegate = self
                manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
                if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { manager.requestLocation() }
            }
        } onCancel: {
            Task { @MainActor in
                if self.requestID == token { self.finish(nil) }
            }
        }
    }

    private var requestID: UUID?

    private func finish(_ location: CLLocation?) {
        requestID = nil
        manager.stopUpdatingLocation()
        manager.delegate = nil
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
        let last = locations.last { $0.horizontalAccuracy >= 0 && CLLocationCoordinate2DIsValid($0.coordinate) }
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
        let day = TripDay.today
        return BookingStore.shared.bookings.filter {
            $0.camp != nil && !$0.cancelled && TravelBooking.dayIndex($0.start) <= day
        }.sorted { $0.start < $1.start }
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
        guard CLLocationCoordinate2DIsValid(from), CLLocationCoordinate2DIsValid(to) else { return nil }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        request.transportType = .automobile
        guard let route = try? await MKDirections(request: request).calculate().routes.first else { return nil }
        return (route.distance / 1000, Safe.int(route.expectedTravelTime / 60))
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
        if TravelBooking.dayIndex(last.end) > TravelBooking.dayIndex(nextDay(today)) {
            last.end = nextDay(today)
            guard BookingStore.shared.store(last) else { return }
        }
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
                guard store.upsert(trip) else { return }
            }
        }
        endedAfter = last.id.uuidString
    }

    /// The entry of last night, when the phone is still at that place (within 300 m): the stay just goes on.
    static func ongoing(at location: CLLocation) -> TravelBooking? {
        guard let last = entries.last, canExtend(last, at: location, endedAfter: endedAfter) else { return nil }
        return last
    }

    static func canExtend(_ last: TravelBooking, at location: CLLocation, endedAfter: String?) -> Bool {
        guard endedAfter != last.id.uuidString, let lat = last.lat, let lon = last.lon,
              abs(lat) <= 90, abs(lon) <= 180,
              TravelBooking.dayIndex(last.end) >= TripDay.today else { return false }
        return location.distance(from: CLLocation(latitude: lat, longitude: lon)) <= 300
    }

    /// Logs tonight at this position. Returns the stored entry.
    @discardableResult
    static func log(at location: CLLocation, name: String, city: String, country: String?, kind: CampKind, note: String,
                    startedFrom: String = "") async -> TravelBooking? {
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if var same = ongoing(at: location) {
            // one more night at the same place
            if TravelBooking.dayIndex(same.end) <= TravelBooking.dayIndex(today) { same.end = nextDay(today) }
            same.camp = kind.rawValue
            if !cleanNote.isEmpty { same.note = cleanNote }
            guard BookingStore.shared.store(same), coverByTrip(same) else { return nil }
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
        guard BookingStore.shared.store(entry), coverByTrip(entry, fresh: fresh) else { return nil }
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
        // While Maps was busy a sync could have edited or deleted the night.
        if let origin, let way = await drive(from: origin, to: location.coordinate),
           var current = BookingStore.shared.bookings.first(where: { $0.id == entry.id }), !current.cancelled,
           current.camp != nil, current.lat == entry.lat, current.lon == entry.lon {
            current.driveKm = way.km
            current.driveMinutes = way.minutes
            if BookingStore.shared.store(current) { return current }
        }
        return entry
    }

    /// Nights on the road belong to a trip: the one that covers today is stretched, otherwise a new one begins.
    private static func coverByTrip(_ entry: TravelBooking, fresh: Bool = false) -> Bool {
        let store = TripStore.shared
        // (a trip's days and a stay's days are calendar days, counted alike)
        let day = TravelBooking.dayIndex(entry.start), end = TravelBooking.dayIndex(entry.end)
        if !fresh, var trip = store.trips.first(where: { $0.firstDay <= day && $0.lastDay >= day }) {
            guard trip.lastDay < end else { return true }
            trip.end = TripDay.stored(end)
            return store.upsert(trip)
        } else {
            return store.upsert(Trip(name: String(localized: "Unterwegs \(entry.startDay.formatted(.dateTime.month(.wide).year()))"),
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
                            let entry = await CampLog.log(at: location, name: title, city: city, country: country, kind: kind,
                                                         note: note, startedFrom: firstNight ? startedFrom : "")
                            saving = false
                            if entry != nil { dismiss() }
                        }
                    }
                    .disabled(location == nil || saving)
                }
            }
            .task { await locate() }
        }
    }

    private func locate() async {
        let found = await locator.current()
        guard !Task.isCancelled else { return }
        guard let found else { failed = true; return }
        failed = false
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
