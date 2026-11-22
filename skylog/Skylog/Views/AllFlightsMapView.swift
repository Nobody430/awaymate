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
    @State private var camera: MapCameraPosition = .automatic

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
            Map(position: $camera) {
                ForEach(routes(flights)) { r in
                    MapPolyline(MKGeodesicPolyline(coordinates: [r.from, r.to], count: 2))
                        .stroke(r.upcoming ? Theme.accent : Color(red: 1, green: 0.82, blue: 0.4).opacity(0.85),
                                style: StrokeStyle(lineWidth: min(5, 1.5 + Double(r.count) * 0.5), lineCap: .round))
                }
                ForEach(airports(flights)) { ap in
                    Annotation(ap.id, coordinate: ap.coordinate) {
                        Circle().fill(.white).frame(width: 7, height: 7).shadow(color: .white.opacity(0.8), radius: 3)
                    }
                    .annotationTitles(.hidden)
                }
                ForEach(flights.filter(\.isInAir)) { f in
                    if let p = f.planePosition() {
                        Annotation(f.number, coordinate: p.coordinate) { PlaneMarker(heading: p.heading) }
                    }
                }
            }
            .mapStyle(.imagery(elevation: .realistic))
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
            .onAppear {
                // start far out, over where most of the flying happens, so the globe is visible
                let points = airports(flights).map(\.coordinate)
                guard !points.isEmpty else { return }
                let lat = points.map(\.latitude).reduce(0, +) / Double(points.count)
                let lon = points.map(\.longitude).reduce(0, +) / Double(points.count)
                camera = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), distance: 22_000_000))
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
