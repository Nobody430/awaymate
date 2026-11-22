import SwiftUI
import Charts

struct FlightStats {
    let flights: [Flight]

    var count: Int { flights.count }
    var distance: Double { flights.compactMap(\.computedDistanceKm).reduce(0, +) }
    /// Flights without times are estimated from the distance (≈ 800 km/h + 30 min)
    var minutes: Int {
        flights.reduce(0) { sum, f in
            sum + (f.durationMinutes ?? f.computedDistanceKm.map { Int($0 / 800 * 60) + 30 } ?? 0)
        }
    }
    var airports: Set<String> { Set(flights.flatMap { [$0.departure.code, $0.arrival.code] }.filter { $0 != "???" }) }
    var countries: Set<String> { Set(flights.flatMap { [$0.departure.countryCode, $0.arrival.countryCode] }.compactMap { $0?.uppercased() }) }
    var longest: Flight? { flights.max { ($0.computedDistanceKm ?? 0) < ($1.computedDistanceKm ?? 0) } }

    func top(_ key: (Flight) -> [String?], limit: Int = 5) -> [(String, Int)] {
        var counts: [String: Int] = [:]
        for f in flights { for k in key(f).compactMap({ $0 }) where !k.isEmpty { counts[k, default: 0] += 1 } }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(limit).map { ($0.key, $0.value) }
    }

    var monthly: [(month: Date, count: Int)] {
        let cal = Calendar.current
        var counts: [Date: Int] = [:]
        for f in flights {
            if let m = cal.date(from: cal.dateComponents([.year, .month], from: f.sortDate)) { counts[m, default: 0] += 1 }
        }
        return counts.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}

struct StatsView: View {
    @Environment(FlightStore.self) private var store
    @State private var year: Int? = nil
    @State private var includeUpcoming = false

    private var years: [Int] {
        Set(store.flights.map { Calendar.current.component(.year, from: $0.sortDate) }).sorted(by: >)
    }

    private var stats: FlightStats {
        var base = (includeUpcoming ? store.flights : store.past).filter { $0.normalizedStatus != .canceled }
        if let year { base = base.filter { Calendar.current.component(.year, from: $0.sortDate) == year } }
        return FlightStats(flights: base)
    }

    var body: some View {
        NavigationStack {
            let s = stats
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    filters
                    if s.count == 0 {
                        ContentUnavailableView("Noch keine Statistik", systemImage: "chart.bar",
                                               description: Text("Sobald du Flüge hinzugefügt hast, erscheinen hier deine Zahlen."))
                    } else {
                        hero(s)

                        section(String(localized: "Wo du warst")) { PlacesCard(flights: s.flights) }

                        if s.monthly.count > 1 {
                            section(String(localized: "Flüge pro Monat")) {
                                Chart(s.monthly, id: \.month) { item in
                                    BarMark(x: .value("Monat", item.month, unit: .month), y: .value("Flüge", item.count))
                                        .foregroundStyle(LinearGradient(colors: [Theme.accent, Theme.accent.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                                        .cornerRadius(4)
                                }
                                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
                                .frame(height: 170)
                                .padding()
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                        }

                        if let l = s.longest, let km = l.computedDistanceKm {
                            section(String(localized: "Längster Flug")) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text("\(l.departure.code) → \(l.arrival.code)").font(.system(.title, design: .rounded).weight(.bold))
                                    Spacer()
                                    Text(Fmt.km(km)).font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(Theme.accent)
                                }
                                .padding()
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                        }

                        section(String(localized: "Am häufigsten")) {
                            topList(String(localized: "Airlines"), "airplane.circle.fill", s.top { [$0.airlineName] })
                            topList(String(localized: "Flughäfen"), "building.2.fill", s.top { [$0.departure.iata ?? $0.departure.icao, $0.arrival.iata ?? $0.arrival.icao] })
                            topList(String(localized: "Strecken"), "arrow.left.arrow.right", s.top { $0.departure.code == "???" || $0.arrival.code == "???" ? [] : ["\($0.departure.code) → \($0.arrival.code)"] })
                            topList(String(localized: "Flugzeugtypen"), "airplane", s.top { [$0.aircraftModel] })
                        }

                        section(String(localized: "Mehr")) {
                            YearReviewCard(stats: s, title: year.map { String(localized: "Mein Flugjahr \(String($0))") } ?? String(localized: "Meine Flüge"))
                            PunctualityCard(flights: s.flights)
                            AircraftCollectionCard(flights: s.flights)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Statistik")
        }
    }

    /// Years as chips instead of a menu, so the choice is visible.
    private var filters: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(String(localized: "Gesamt"), selected: year == nil) { year = nil }
                    ForEach(years, id: \.self) { y in chip(String(y), selected: year == y) { year = y } }
                }
            }
            // on its own line, so it is always in view however many years there are
            Toggle("Geplante Flüge mitzählen", isOn: $includeUpcoming).font(.subheadline).tint(Theme.accent)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(selected ? Theme.accent : Theme.card, in: Capsule())
                .foregroundStyle(selected ? Color.black : Color.primary)
        }
        .buttonStyle(.plain)
    }

    /// The numbers that matter, large: flights first, then distance, time in the air and countries.
    private func hero(_ s: FlightStats) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(s.count)).font(.system(size: 76, weight: .bold, design: .rounded)).monospacedDigit()
                Text("Flüge").font(.title3.weight(.medium)).opacity(0.8)
            }
            HStack(alignment: .top, spacing: 0) {
                figure(Fmt.km(s.distance), String(localized: "Distanz"))
                figure(Fmt.duration(s.minutes), String(localized: "In der Luft"))
                figure(String(format: "%.1f×", s.distance / 40_075), String(localized: "Um die Erde"))
            }
            Divider().overlay(Color.white.opacity(0.25))
            HStack(alignment: .top, spacing: 0) {
                figure("\(s.countries.count)", String(localized: "Länder"))
                figure("\(s.airports.count)", String(localized: "Flughäfen"))
                figure("\(Set(s.flights.compactMap(\.airlineName)).count)", String(localized: "Airlines"))
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(
            LinearGradient(colors: [Color(red: 0.16, green: 0.36, blue: 0.86), Color(red: 0.07, green: 0.12, blue: 0.34)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func figure(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).opacity(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.bold))
            content()
        }
    }

    /// A ranking: the first entry large, the others as bars relative to it.
    @ViewBuilder
    private func topList(_ title: String, _ icon: String, _ items: [(String, Int)]) -> some View {
        if !items.isEmpty {
            let maxCount = Double(max(items.first?.1 ?? 1, 1))
            VStack(alignment: .leading, spacing: 12) {
                Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(Array(items.enumerated()), id: \.offset) { pair in
                    let index = pair.offset, item = pair.element
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.0).font(index == 0 ? .headline : .subheadline).lineLimit(1)
                            Spacer()
                            Text("\(item.1)").font(.subheadline.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(index == 0 ? Theme.accent : Color.secondary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.07))
                                Capsule().fill(LinearGradient(colors: [Theme.accent, Theme.accent.opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(8, geo.size.width * Double(item.1) / maxCount))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}
