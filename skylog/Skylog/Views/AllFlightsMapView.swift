import SwiftUI
import MapKit
import CoreLocation

struct AirportPoint: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
}

/// One line per route, however often it was flown.
struct MapRoute: Identifiable {
    let id: String
    let from: CLLocationCoordinate2D
    let to: CLLocationCoordinate2D
    var count = 1
    var upcoming = false
}

/// All flights on the dotted world map: the countries flown to lit up, routes as dotted lines, totals below.
struct AllFlightsMapView: View {
    @Environment(FlightStore.self) private var store
    @State private var showPast = true

    private var visible: [Flight] {
        store.flights.filter { (showPast || !$0.isPast) && $0.normalizedStatus != .canceled }
    }

    var body: some View {
        let flights = visible
        let stats = FlightStats(flights: flights)
        let places = BookingStore.shared.bookings.compactMap { b -> CLLocationCoordinate2D? in
            guard !b.cancelled, let lat = b.lat, let lon = b.lon else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: String(localized: "Karte")).font(Board.mono(15, .semibold)).tracking(4).textCase(.uppercase).foregroundStyle(Board.amber)
                Spacer()
                HStack(spacing: 0) {
                    choice(String(localized: "Alle"), selected: showPast) { showPast = true }
                    choice(String(localized: "Geplant"), selected: !showPast) { showPast = false }
                }
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Board.rule, lineWidth: 1))
            }
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 8)
            DotWorldMap(lit: stats.countries, routes: DotWorldMap.routes(flights), airports: DotWorldMap.airports(flights), places: places,
                        planes: flights.filter(\.isInAir).compactMap { $0.planePosition()?.coordinate })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 0) {
                BoardRow(label: String(localized: "Flüge"), value: String(stats.count))
                BoardRow(label: String(localized: "Distanz"), value: Fmt.km(stats.distance))
                BoardRow(label: String(localized: "Länder"), value: String(stats.countries.count))
                BoardRow(label: String(localized: "Flughäfen"), value: String(stats.airports.count))
            }
            .padding(.horizontal, 18).padding(.bottom, 10)
        }
        .background(Board.bg.ignoresSafeArea())
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).font(Board.mono(12, .semibold)).textCase(.uppercase)
                .foregroundStyle(selected ? Board.bg : Board.dim)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(selected ? Board.amber : Color.clear, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }
}
