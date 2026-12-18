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
    let stays: [TravelBooking]
    @State private var picked: String?
    @State private var byHand = Scratched.countries
    @State private var importing = false
    @State private var listing = false

    var body: some View {
        let stats = FlightStats(flights: flights)
        let stays = self.stays.filter { $0.lat != nil && $0.lon != nil }
        let places = stays.map { CLLocationCoordinate2D(latitude: $0.lat ?? 0, longitude: $0.lon ?? 0) }
        let known = stats.countries.union(stays.compactMap { Countries.code($0.country) })
        let visited = known.union(byHand)
        let share = "\(min(100, visited.count * 100 / 195)) %"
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
            Button { listing = true } label: {
                BoardRow(label: String(localized: "Länder aus der Liste wählen"), value: "→")
            }
            .buttonStyle(.plain)
            Button { importing = true } label: {
                BoardRow(label: String(localized: "Aus Google Maps übernehmen"), value: "→")
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $listing) { CountryListView(known: known, byHand: $byHand) }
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

/// Every country as a list, by continent, to tick the ones one has been to – tapping a small country on the map
/// is fiddly. Countries that flights or logged nights already light are shown ticked and cannot be unticked here.
struct CountryListView: View {
    let known: Set<String>
    @Binding var byHand: Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private static let order = ["EU", "AS", "AF", "NA", "SA", "OC"]
    private static func title(_ continent: String) -> String {
        switch continent {
        case "EU": return String(localized: "Europa")
        case "AS": return String(localized: "Asien")
        case "AF": return String(localized: "Afrika")
        case "NA": return String(localized: "Nordamerika")
        case "SA": return String(localized: "Südamerika")
        default: return String(localized: "Ozeanien")
        }
    }

    private struct Row: Identifiable {
        let code: String
        let name: String
        var id: String { code }
    }

    private func countries(_ continent: String) -> [Row] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        return FlightStats.continents.filter { $0.value == continent }
            .map { Row(code: $0.key, name: CountryInfo.name($0.key)) }
            .filter { needle.isEmpty || $0.name.localizedCaseInsensitiveContains(needle) || $0.code.caseInsensitiveCompare(needle) == .orderedSame }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Self.order, id: \.self) { continent in
                    let rows = countries(continent)
                    if !rows.isEmpty {
                        let done = rows.filter { known.contains($0.code) || byHand.contains($0.code) }.count
                        Section {
                            ForEach(rows) { row in
                                let fixed = known.contains(row.code), on = fixed || byHand.contains(row.code)
                                Button {
                                    guard !fixed else { return }
                                    if byHand.contains(row.code) { byHand.remove(row.code) } else { byHand.insert(row.code) }
                                    Scratched.countries = byHand
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(verbatim: row.name).foregroundStyle(.primary)
                                            if fixed {
                                                Text("Aus deinen Flügen und Übernachtungen").font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer(minLength: 8)
                                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(on ? (fixed ? Color.secondary : Theme.accent) : Color.secondary.opacity(0.5))
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        } header: {
                            Text(verbatim: "\(Self.title(continent)) · \(done)/\(rows.count)")
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: Text("Land suchen"))
            .navigationTitle("Wo warst du schon?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}
