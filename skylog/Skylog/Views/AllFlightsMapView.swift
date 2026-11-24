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

/// Countries marked as visited by hand – the ones no flight in the app leads to.
enum Scratched {
    static var countries: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "scratchedCountries") ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: "scratchedCountries") }
    }
}

/// The world as a scratch map: every country one has been to is lit. Flights and logged nights light theirs by
/// themselves; any other country is marked with a tap.
struct AllFlightsMapView: View {
    @Environment(FlightStore.self) private var store
    @State private var showPast = true
    @State private var picked: String?
    @State private var byHand = Scratched.countries

    private var visible: [Flight] {
        store.flights.filter { (showPast || !$0.isPast) && $0.normalizedStatus != .canceled }
    }

    var body: some View {
        let flights = visible
        let stats = FlightStats(flights: flights)
        let stays = BookingStore.shared.bookings.filter { !$0.cancelled && $0.lat != nil && $0.lon != nil }
        let places = stays.map { CLLocationCoordinate2D(latitude: $0.lat ?? 0, longitude: $0.lon ?? 0) }
        let known = stats.countries.union(stays.compactMap { $0.country?.uppercased() })
        let visited = known.union(byHand)
        let share = "\(visited.count * 100 / 195) %"
        let continents = Set(visited.compactMap { FlightStats.continents[$0] }).count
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
            DotWorldMap(lit: visited, routes: DotWorldMap.routes(flights), airports: DotWorldMap.airports(flights), places: places,
                        planes: flights.filter(\.isInAir).compactMap { $0.planePosition()?.coordinate },
                        wholeWorld: true, picked: picked, onPick: { picked = picked == $0 ? nil : $0 })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            pickBar(known: known)
            VStack(spacing: 0) {
                BoardRow(label: String(localized: "Länder"), value: String(localized: "\(visited.count) von 195"),
                         note: String(localized: "\(share) der Welt · tippe ein Land an, um es zu markieren"))
                BoardRow(label: String(localized: "Kontinente"), value: String(localized: "\(continents) von 6"))
                BoardRow(label: String(localized: "Flüge"), value: String(stats.count), note: Fmt.km(stats.distance))
            }
            .padding(.horizontal, 18).padding(.bottom, 10)
        }
        .background(Board.bg.ignoresSafeArea())
    }

    /// What was tapped, and the one thing to do with it.
    @ViewBuilder
    private func pickBar(known: Set<String>) -> some View {
        if let code = picked {
            HStack(spacing: 10) {
                Text(verbatim: CountryInfo.name(code)).font(Board.mono(14, .semibold)).textCase(.uppercase).foregroundStyle(Board.fg).lineLimit(1)
                Spacer(minLength: 8)
                if known.contains(code) {
                    Text(verbatim: String(localized: "Besucht")).font(Board.mono(12)).textCase(.uppercase).foregroundStyle(Board.amber)
                } else {
                    Button {
                        if byHand.contains(code) { byHand.remove(code) } else { byHand.insert(code) }
                        Scratched.countries = byHand
                    } label: {
                        Text(verbatim: byHand.contains(code) ? String(localized: "Markierung entfernen") : String(localized: "War ich schon"))
                            .font(Board.mono(12, .semibold)).textCase(.uppercase)
                            .foregroundStyle(Board.bg)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Board.amber, in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
        }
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
