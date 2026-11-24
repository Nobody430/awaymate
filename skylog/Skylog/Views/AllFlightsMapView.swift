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
/// themselves; any other country is marked with a tap. Part of the statistics.
struct ScratchMap: View {
    let flights: [Flight]
    @State private var picked: String?
    @State private var byHand = Scratched.countries
    @State private var importing = false

    var body: some View {
        let stats = FlightStats(flights: flights)
        let stays = BookingStore.shared.bookings.filter { !$0.cancelled && $0.lat != nil && $0.lon != nil }
        let places = stays.map { CLLocationCoordinate2D(latitude: $0.lat ?? 0, longitude: $0.lon ?? 0) }
        let known = stats.countries.union(stays.compactMap { $0.country?.uppercased() })
        let visited = known.union(byHand)
        let share = "\(visited.count * 100 / 195) %"
        let continents = Set(visited.compactMap { FlightStats.continents[$0] }).count
        VStack(alignment: .leading, spacing: 0) {
            DotWorldMap(lit: visited, routes: DotWorldMap.routes(flights), airports: DotWorldMap.airports(flights), places: places,
                        planes: flights.filter(\.isInAir).compactMap { $0.planePosition()?.coordinate },
                        wholeWorld: true, picked: picked, onPick: { picked = picked == $0 ? nil : $0 })
                .frame(height: 250)
            pickBar(known: known)
            BoardRow(label: String(localized: "Länder"), value: String(localized: "\(visited.count) von 195"),
                     note: String(localized: "\(share) der Welt · tippe ein Land an, um es zu markieren"))
            BoardRow(label: String(localized: "Kontinente"), value: String(localized: "\(continents) von 6"))
            Button { importing = true } label: {
                BoardRow(label: String(localized: "Aus Google Maps übernehmen"), value: "→")
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $importing, onDismiss: { byHand = Scratched.countries }) { TimelineImportView(known: visited) }
    }

    /// What was tapped, and the one thing to do with it.
    @ViewBuilder
    private func pickBar(known: Set<String>) -> some View {
        if let code = picked {
            HStack(spacing: 10) {
                Text(verbatim: CountryInfo.name(code)).font(Board.mono(14, .semibold)).textCase(.uppercase).foregroundStyle(Board.fg).lineLimit(1)
                Spacer(minLength: 8)
                if known.contains(code) {
                    Text(verbatim: String(localized: "Besucht")).font(Board.mono(12)).textCase(.uppercase).foregroundStyle(Board.accent)
                } else {
                    Button {
                        if byHand.contains(code) { byHand.remove(code) } else { byHand.insert(code) }
                        Scratched.countries = byHand
                    } label: {
                        Text(verbatim: byHand.contains(code) ? String(localized: "Markierung entfernen") : String(localized: "War ich schon"))
                            .font(Board.mono(12, .semibold)).textCase(.uppercase)
                            .foregroundStyle(Board.bg)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Board.accent, in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
        }
    }
}
