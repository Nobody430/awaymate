import SwiftUI
import MapKit

/// Where the plane that will fly our flight is right now, on a map. Uses the free position networks only
/// (by transponder code, registration or the inbound leg's callsign) and asks again every 20 seconds while open.
struct InboundMapView: View {
    let flight: Flight
    let inbound: InboundFlight

    @State private var position: LivePosition?
    @State private var asked = false
    @State private var camera: MapCameraPosition = .automatic
    @Environment(\.dismiss) private var dismiss

    /// Is this aircraft on the inbound leg's way to our departure airport? The same flight number flies every day and
    /// the aircraft assigned earlier may have been swapped: yesterday's plane, by now on another continent, was shown
    /// as "ours" with 9700 km to go. A fix far off the line from where the inbound starts to where we board is not it.
    private func fits(_ p: LivePosition) -> Bool {
        guard let to = flight.departure.coordinate, let info = AirportLookup.knownInfo(inbound.fromCode),
              let lat = info.lat, let lon = info.lon else { return true }
        let from = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        return Geo.distanceKm(from, p.coordinate) + Geo.distanceKm(p.coordinate, to) <= Geo.distanceKm(from, to) * 1.3 + 300
    }

    private func find() async -> LivePosition? {
        if let hex = flight.icao24, let fix = await LiveADSB.lookup(hex: hex), fits(fix.position) { return fix.position }
        if let reg = flight.aircraftReg, let fix = await LiveADSB.lookup(registration: reg), fits(fix.position) { return fix.position }
        if let cs = LiveADSB.callsign(for: inbound.number), let fix = await LiveADSB.lookup(callsign: cs), fits(fix.position) { return fix.position }
        return nil
    }

    /// Kilometres still to fly to our departure airport.
    private var remaining: Double? {
        guard let p = position, let a = flight.departure.coordinate else { return nil }
        return CLLocation(latitude: p.lat, longitude: p.lon).distance(from: CLLocation(latitude: a.latitude, longitude: a.longitude)) / 1000
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Map(position: $camera) {
                    if let a = flight.departure.coordinate {
                        Annotation(flight.departure.code, coordinate: a) { AirportDot() }
                        if let p = position, !p.onGround {
                            MapPolyline(MKGeodesicPolyline(coordinates: [p.coordinate, a], count: 2))
                                .stroke(Theme.accent.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [6, 6]))
                        }
                    }
                    if let p = position {
                        Annotation(inbound.number, coordinate: p.coordinate) { PlaneMarker(heading: p.heading ?? 90) }
                    }
                }
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(inbound.headline).font(.headline)
                    Text(inbound.detail(tz: flight.departure.tz)).font(.subheadline)
                    if let p = position {
                        if p.onGround {
                            Text("Am Boden").font(.subheadline).foregroundStyle(.secondary)
                        } else if let km = remaining {
                            Text("Noch \(Fmt.km(km)) bis \(flight.departure.code)").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Text("Live · \(p.source) · \(p.timestamp.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if asked {
                        Text("Position gerade nicht bekannt. Über dem Meer und in abgelegenen Gegenden gibt es oft keinen Empfang.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .navigationTitle("Dein Flugzeug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .task {
                while !Task.isCancelled {
                    // a miss keeps the last known place on the map
                    if let p = await find() { position = p }
                    asked = true
                    try? await Task.sleep(for: .seconds(20))
                }
            }
        }
    }
}
