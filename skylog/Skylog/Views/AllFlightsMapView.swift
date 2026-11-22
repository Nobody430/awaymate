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

/// All flights on a globe: routes as glowing arcs (thicker the more often flown), airports as dots, totals below.
struct AllFlightsMapView: View {
    @Environment(FlightStore.self) private var store
    @State private var showPast = true

    private var visible: [Flight] {
        store.flights.filter { (showPast || !$0.isPast) && $0.normalizedStatus != .canceled }
    }

    private func routes(_ flights: [Flight]) -> [MapRoute] {
        var byKey: [String: MapRoute] = [:]
        for f in flights {
            guard let a = f.departure.coordinate, let b = f.arrival.coordinate else { continue }
            // there and back is the same line
            let key = [f.departure.code, f.arrival.code].sorted().joined(separator: "-")
            var r = byKey[key] ?? MapRoute(id: key, from: a, to: b, count: 0)
            r.count += 1
            if !f.isPast { r.upcoming = true }
            byKey[key] = r
        }
        return byKey.values.sorted { $0.count < $1.count }
    }

    private func airports(_ flights: [Flight]) -> [AirportPoint] {
        var seen: [String: CLLocationCoordinate2D] = [:]
        for f in flights {
            for e in [f.departure, f.arrival] {
                if let c = e.coordinate { seen[e.code] = c }
            }
        }
        return seen.map { AirportPoint(id: $0.key, coordinate: $0.value) }
    }

    var body: some View {
        NavigationStack {
            let flights = visible
            let stats = FlightStats(flights: flights)
            FlightGlobe(flights: flights)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 0) {
                    total("\(stats.count)", String(localized: "Flüge"))
                    total(Fmt.km(stats.distance), String(localized: "Distanz"))
                    total("\(stats.countries.count)", String(localized: "Länder"))
                    total("\(stats.airports.count)", String(localized: "Flughäfen"))
                }
                .padding(.vertical, 12).padding(.horizontal, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal).padding(.bottom, 8)
            }
            .navigationTitle("Karte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Anzeige", selection: $showPast) {
                        Text("Alle").tag(true)
                        Text("Geplant").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }
            }
        }
    }

    private func total(_ value: String, _ title: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.headline, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
