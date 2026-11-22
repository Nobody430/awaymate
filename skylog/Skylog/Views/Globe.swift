import SwiftUI
import MapKit

/// Outlines of the countries of the world (Natural Earth, public domain), bundled with the app.
enum CountryShapes {
    struct Shape: Identifiable {
        let id: String
        let coordinates: [CLLocationCoordinate2D]
    }

    /// Country code → rings, each a flat list of latitude, longitude, latitude, longitude …
    private static let all: [String: [[Double]]] = {
        guard let url = Bundle.main.url(forResource: "countries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dict = try? JSONDecoder().decode([String: [[Double]]].self, from: data) else { return [:] }
        return dict
    }()

    static func shapes(_ codes: Set<String>) -> [Shape] {
        codes.sorted().flatMap { code in
            (all[code.uppercased()] ?? []).enumerated().map { index, ring in
                Shape(id: "\(code)-\(index)", coordinates: stride(from: 0, to: ring.count - 1, by: 2).map {
                    CLLocationCoordinate2D(latitude: ring[$0], longitude: ring[$0 + 1])
                })
            }
        }
    }
}

/// The world as a globe: the countries you have been to are filled in, routes are arcs, airports are dots.
struct FlightGlobe: View {
    let flights: [Flight]
    /// The country the flights start from most often is "home" and drawn more quietly
    var showRoutes = true
    @State private var camera: MapCameraPosition = .automatic

    private var routes: [MapRoute] {
        var byKey: [String: MapRoute] = [:]
        for f in flights {
            guard let a = f.departure.coordinate, let b = f.arrival.coordinate else { continue }
            let key = [f.departure.code, f.arrival.code].sorted().joined(separator: "-")
            var r = byKey[key] ?? MapRoute(id: key, from: a, to: b, count: 0)
            r.count += 1
            if !f.isPast { r.upcoming = true }
            byKey[key] = r
        }
        return byKey.values.sorted { $0.count < $1.count }
    }

    private var airports: [AirportPoint] {
        var seen: [String: CLLocationCoordinate2D] = [:]
        for f in flights {
            for e in [f.departure, f.arrival] {
                if let c = e.coordinate { seen[e.code] = c }
            }
        }
        return seen.map { AirportPoint(id: $0.key, coordinate: $0.value) }
    }

    private var countries: Set<String> {
        Set(flights.flatMap { [$0.departure.countryCode, $0.arrival.countryCode] }.compactMap { $0?.uppercased() })
    }

    var body: some View {
        Map(position: $camera) {
            ForEach(CountryShapes.shapes(countries)) { shape in
                MapPolygon(coordinates: shape.coordinates)
                    .foregroundStyle(Theme.accent.opacity(0.45))
                    .stroke(Color.white.opacity(0.7), lineWidth: 1)
            }
            if showRoutes {
                ForEach(routes) { r in
                    MapPolyline(MKGeodesicPolyline(coordinates: [r.from, r.to], count: 2))
                        .stroke(r.upcoming ? Color.white : Color(red: 1, green: 0.82, blue: 0.4),
                                style: StrokeStyle(lineWidth: min(4, 1.2 + Double(r.count) * 0.4), lineCap: .round))
                }
            }
            ForEach(airports) { ap in
                Annotation(ap.id, coordinate: ap.coordinate) {
                    Circle().fill(.white).frame(width: 6, height: 6).shadow(color: .white.opacity(0.8), radius: 3)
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
        .onAppear(perform: centre)
        .onChange(of: flights.count) { _, _ in centre() }
    }

    /// Far out, over the middle of everything flown, so the whole globe with all countries is in view.
    private func centre() {
        let points = airports.map(\.coordinate)
        guard !points.isEmpty else { return }
        // average on the sphere, so that Europe and the Americas meet over the Atlantic and not somewhere odd
        var x = 0.0, y = 0.0, z = 0.0
        for p in points {
            let lat = p.latitude * .pi / 180, lon = p.longitude * .pi / 180
            x += cos(lat) * cos(lon); y += cos(lat) * sin(lon); z += sin(lat)
        }
        let lon = atan2(y, x) * 180 / .pi
        let lat = atan2(z, (x * x + y * y).squareRoot()) * 180 / .pi
        camera = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), distance: 26_000_000))
    }
}
