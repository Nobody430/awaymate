import SwiftUI
import CoreLocation

/// The look of a departure board in the app's blue: monospaced, one row per fact.
enum Board {
    static let bg = Color(red: 0.035, green: 0.043, blue: 0.06)
    static let cell = Color(red: 0.085, green: 0.1, blue: 0.135)
    /// The blue used everywhere else in the app
    static let accent = Theme.accent
    static let fg = Color(red: 0.93, green: 0.95, blue: 0.98)
    static let dim = Color(red: 0.5, green: 0.55, blue: 0.64)
    static let rule = Color(red: 0.14, green: 0.165, blue: 0.22)
    /// Land nobody has been to yet, on the dotted map
    static let land = Color(red: 0.17, green: 0.2, blue: 0.27)

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// A number on split flaps, one cell per character.
struct FlapNumber: View {
    let text: String
    var size: CGFloat = 58
    var tint: Color = Board.accent

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(text.enumerated()), id: \.offset) { pair in
                Text(verbatim: String(pair.element))
                    .font(Board.mono(size, .semibold))
                    .foregroundStyle(tint)
                    .frame(width: size * 0.74, height: size * 1.2)
                    .background(Board.cell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(Rectangle().fill(Board.bg).frame(height: 2))
            }
        }
    }
}

private struct BoardLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

struct BoardRule: View {
    var body: some View {
        BoardLine().stroke(Board.rule, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
    }
}

/// One fact: what it is on the left, the value in amber on the right, an optional line of detail below.
struct BoardRow: View {
    let label: String
    let value: String
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: label).foregroundStyle(Board.dim)
                Spacer(minLength: 8)
                Text(verbatim: value).fontWeight(.semibold).foregroundStyle(Board.accent).multilineTextAlignment(.trailing)
            }
            .textCase(.uppercase)
            if let note, !note.isEmpty {
                Text(verbatim: note).font(Board.mono(11)).foregroundStyle(Board.dim)
            }
        }
        .font(Board.mono(13))
        .padding(.vertical, 9)
        .overlay(alignment: .top) { BoardRule() }
    }
}

struct BoardSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(Board.mono(11, .medium)).tracking(3).textCase(.uppercase)
                .foregroundStyle(Board.fg)
                .padding(.bottom, 8)
            content
        }
    }
}

/// A bar of segments, like the level meter of an old display.
struct SegmentBar: View {
    let fraction: Double

    var body: some View {
        let lit = Int((min(max(fraction, 0), 1) * 24).rounded(.up))
        HStack(spacing: 2) {
            ForEach(0..<24, id: \.self) { i in
                Rectangle().fill(i < lit ? Board.accent : Board.cell).frame(height: 5)
            }
        }
    }
}

/// A ranking: name, count and a segment bar relative to the first entry.
struct BoardRanking: View {
    let title: String
    let items: [(String, Int)]

    var body: some View {
        let top = Double(max(items.first?.1 ?? 1, 1))
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).font(Board.mono(11)).tracking(1).textCase(.uppercase).foregroundStyle(Board.dim).padding(.vertical, 8)
            ForEach(Array(items.enumerated()), id: \.offset) { pair in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: pair.element.0).lineLimit(1).textCase(.uppercase).foregroundStyle(Board.fg)
                        Spacer(minLength: 8)
                        Text(verbatim: String(pair.element.1)).fontWeight(.semibold).foregroundStyle(Board.accent)
                    }
                    SegmentBar(fraction: Double(pair.element.1) / top)
                }
                .font(Board.mono(13))
                .padding(.vertical, 8)
                .overlay(alignment: .top) { BoardRule() }
            }
        }
    }
}

/// Twelve columns of lamps, one per month of the year.
struct MonthLamps: View {
    let values: [Int]
    var tint: Color = Board.accent

    var body: some View {
        let top = Double(max(values.max() ?? 1, 1))
        let labels = YearReview.calendar.veryShortMonthSymbols
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<min(values.count, 12), id: \.self) { m in
                let lit = values[m] == 0 ? 0 : max(1, Int((Double(values[m]) / top * 6).rounded()))
                VStack(spacing: 3) {
                    ForEach(0..<6, id: \.self) { row in
                        RoundedRectangle(cornerRadius: 1.5).fill(6 - row <= lit ? tint : Board.cell).frame(width: 13, height: 6)
                    }
                    Text(verbatim: m < labels.count ? labels[m] : "").font(Board.mono(9)).foregroundStyle(Board.dim)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { BoardRule() }
    }
}

/// Lays stamps out in rows, wrapping at the edge.
struct BoardFlow: Layout {
    var spacing: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
        }
        return CGSize(width: width, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += line + spacing; line = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

/// Country codes as passport stamps, each a little askew.
struct Stamps: View {
    let codes: [String]
    var tint: Color = Board.accent

    var body: some View {
        BoardFlow {
            ForEach(codes, id: \.self) { code in
                let tilt = Double(code.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 9 - 4)
                Text(verbatim: code)
                    .font(Board.mono(12, .semibold)).foregroundStyle(tint)
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(tint, lineWidth: 1.5))
                    .rotationEffect(.degrees(tilt))
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { BoardRule() }
    }
}

// MARK: - More figures from the flights

extension FlightStats {
    static let continents: [String: String] = {
        let groups: [String: String] = [
            "EU": "AD AL AT AX BA BE BG BY CH CY CZ DE DK EE ES FI FO FR GB GG GI GR HR HU IE IM IS IT JE LI LT LU LV MC MD ME MK MT NL NO PL PT RO RS RU SE SI SJ SK SM UA VA XK",
            "AS": "AE AF AM AZ BD BH BN BT CN GE HK ID IL IN IQ IR JO JP KG KH KP KR KW KZ LA LB LK MM MN MO MV MY NP OM PH PK PS QA SA SG SY TH TJ TL TM TR TW UZ VN YE",
            "AF": "AO BF BI BJ BW CD CF CG CI CM CV DJ DZ EG EH ER ET GA GH GM GN GQ GW KE KM LR LS LY MA MG ML MR MU MW MZ NA NE NG RE RW SC SD SL SN SO SS ST SZ TD TG TN TZ UG YT ZA ZM ZW",
            "NA": "AG AI AW BB BL BM BQ BS BZ CA CR CU CW DM DO GD GL GP GT HN HT JM KN KY LC MF MQ MS MX NI PA PM PR SV SX TC TT US VC VG VI",
            "SA": "AR BO BR CL CO EC FK GF GY PE PY SR UY VE",
            "OC": "AS AU CK FJ FM GU KI MH MP NC NF NR NU NZ PF PG PW SB TO TV VU WF WS",
        ]
        var map: [String: String] = [:]
        for (continent, codes) in groups { for code in codes.split(separator: " ") { map[String(code)] = continent } }
        return map
    }()

    var continentCount: Int { Set(countries.compactMap { Self.continents[$0] }).count }

    var shortest: Flight? {
        flights.filter { ($0.computedDistanceKm ?? 0) > 0 }.min { ($0.computedDistanceKm ?? 0) < ($1.computedDistanceKm ?? 0) }
    }

    private var endpoints: [FlightEndpoint] {
        flights.flatMap { [$0.departure, $0.arrival] }.filter { $0.lat != nil && $0.lon != nil }
    }
    var north: FlightEndpoint? { endpoints.max { ($0.lat ?? 0) < ($1.lat ?? 0) } }
    var south: FlightEndpoint? { endpoints.min { ($0.lat ?? 0) < ($1.lat ?? 0) } }
    var east: FlightEndpoint? { endpoints.max { ($0.lon ?? 0) < ($1.lon ?? 0) } }
    var west: FlightEndpoint? { endpoints.min { ($0.lon ?? 0) < ($1.lon ?? 0) } }

    /// Local time of departure at the departure airport. A flight without times still has its day – the day at
    /// the departure airport, as it is written in the flight – so it counts for months and weekdays; only its hour
    /// stays unknown.
    func localDeparture(_ f: Flight) -> DateComponents? {
        var cal = Calendar(identifier: .gregorian)
        guard let dep = f.departure.scheduled ?? f.departure.best else {
            cal.timeZone = TimeZone(identifier: "UTC") ?? .current
            let parts = f.date.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]),
                  let noon = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return nil }
            return cal.dateComponents([.year, .month, .day, .weekday], from: noon)
        }
        cal.timeZone = f.departure.tz
        return cal.dateComponents([.year, .month, .day, .weekday, .hour], from: dep)
    }

    /// The day with the most flights – only worth a row from two flights on.
    var busiestDay: (day: String, count: Int)? {
        var counts: [String: Int] = [:]
        var sample: [String: DateComponents] = [:]
        for f in flights {
            guard let c = localDeparture(f), let y = c.year, let m = c.month, let d = c.day else { continue }
            let key = "\(y)-\(m)-\(d)"
            counts[key, default: 0] += 1
            sample[key] = c
        }
        // the day as it was at the airport, written without a detour over the phone's own time zone
        var utc = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "UTC") ?? .current
        utc.timeZone = zone
        guard let best = counts.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }), best.value >= 2,
              let c = sample[best.key],
              let noon = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day, hour: 12)) else { return nil }
        return (noon.formatted(Date.FormatStyle(timeZone: zone).day().month(.abbreviated).year()), best.value)
    }

    /// Minutes late at arrival, for flights whose planned and real arrival are both known.
    var arrivalDelays: [(flight: Flight, minutes: Int)] {
        flights.compactMap { f -> (flight: Flight, minutes: Int)? in
            guard f.isPast, let planned = f.arrival.scheduled, let real = f.arrival.runway ?? f.arrival.revised else { return nil }
            return (f, Safe.int(real.timeIntervalSince(planned) / 60))
        }
    }

    /// Flights per weekday, 0 = Sunday … 6 = Saturday.
    var weekdays: [Int] {
        var counts = Array(repeating: 0, count: 7)
        for f in flights { if let w = localDeparture(f)?.weekday, (1...7).contains(w) { counts[w - 1] += 1 } }
        return counts
    }

    /// Departures in the morning (5–9), during the day (9–17), in the evening (17–22) and at night.
    var dayParts: [Int] {
        var counts = [0, 0, 0, 0]
        for f in flights {
            guard let h = localDeparture(f)?.hour else { continue }
            counts[h >= 5 && h < 9 ? 0 : h >= 9 && h < 17 ? 1 : h >= 17 && h < 22 ? 2 : 3] += 1
        }
        return counts
    }

    /// Flights per month of the year, January first.
    var monthsOfYear: [Int] {
        var counts = Array(repeating: 0, count: 12)
        for f in flights { if let m = localDeparture(f)?.month, (1...12).contains(m) { counts[m - 1] += 1 } }
        return counts
    }

    var aircraftTypes: [(String, Int)] { top({ [$0.aircraftModel] }, limit: 5) }
    var typeCount: Int { Set(flights.compactMap { $0.aircraftModel }.filter { !$0.isEmpty }).count }
    /// Aircraft (by registration) flown more than once.
    var repeatedAircraft: [(String, Int)] {
        top({ [$0.aircraftReg?.uppercased()] }, limit: 500).filter { $0.1 > 1 }
    }
}

// MARK: - Figures from stays, trips and rides

struct StayStats {
    let stays: [TravelBooking]
    let rides: [TravelBooking]
    let trips: [Trip]
    /// Day index of today when planned nights do not count; nil counts everything.
    let cutoff: Int?

    private let yearRange: Range<Int>?

    /// Use the same selection in the board and the review, keeping the original bookings for editing.
    @MainActor
    static func inTrips(year: Int?, cutoff: Int?) -> StayStats {
        let trips = TripStore.shared.trips
        let bookings = BookingStore.shared.bookings.filter { b in
            let start = TravelBooking.dayIndex(b.start), end = TravelBooking.dayIndex(b.end)
            return trips.contains { start <= $0.lastDay && end >= $0.firstDay }
        }
        return StayStats(bookings: bookings, trips: trips, year: year, cutoff: cutoff)
    }

    init(bookings: [TravelBooking], trips: [Trip], year: Int?, cutoff: Int?) {
        let range = year.map { YearReview.days(in: $0) }
        self.yearRange = range
        self.cutoff = cutoff
        var seen: Set<UUID> = []
        let counted = bookings.filter { booking in
            let start = TravelBooking.dayIndex(booking.start)
            guard !booking.cancelled, start <= (cutoff ?? .max), seen.insert(booking.id).inserted else { return false }
            guard let range else { return true }
            guard range.lowerBound <= (cutoff ?? .max) else { return false }
            if booking.kind == .hotel || booking.kind == .car {
                return start < range.upperBound && max(start + 1, TravelBooking.dayIndex(booking.end)) > range.lowerBound
            }
            return range.contains(start)
        }
        stays = counted.filter { $0.kind == .hotel }
        rides = counted.filter { $0.kind != .hotel && $0.kind != .activity && $0.kind != .other }
        self.trips = trips.filter { trip in
            guard trip.firstDay <= (cutoff ?? .max) else { return false }
            guard let range else { return true }
            return range.lowerBound <= (cutoff ?? .max) && trip.firstDay < range.upperBound && trip.lastDay >= range.lowerBound
        }
    }

    private func firstNight(_ b: TravelBooking) -> Int {
        max(TravelBooking.dayIndex(b.start), yearRange?.lowerBound ?? .min)
    }

    func nights(_ b: TravelBooking) -> Int {
        let end = min(TravelBooking.dayIndex(b.end), cutoff ?? .max, yearRange?.upperBound ?? .max)
        return max(0, end - firstNight(b))
    }

    var totalNights: Int { stays.reduce(0) { $0 + nights($1) } }
    var longest: TravelBooking? { stays.max { nights($0) < nights($1) } }

    private func ranked(_ key: (TravelBooking) -> String) -> [(String, Int)] {
        var counts: [String: Int] = [:], names: [String: String] = [:]
        for b in stays {
            let name = key(b).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            counts[name.lowercased(), default: 0] += nights(b)
            names[name.lowercased()] = names[name.lowercased()] ?? name
        }
        return counts.filter { $0.value > 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .map { (names[$0.key] ?? $0.key, $0.value) }
    }

    /// Nights per booking platform; stays without one are listed under `other`. Camper nights are not bookings.
    func providers(other: String) -> [(String, Int)] { ranked { $0.camp != nil ? "" : $0.provider.isEmpty ? other : $0.provider } }

    var campNights: [TravelBooking] { stays.filter { $0.camp != nil } }
    func nights(of kind: CampKind) -> Int { campNights.filter { $0.camp == kind.rawValue }.reduce(0) { $0 + nights($1) } }
    var campCountries: Set<String> { Set(campNights.compactMap { Countries.code($0.country) }) }
    var drives: [Double] { campNights.compactMap { $0.driveKm }.filter { $0 > 0 } }
    var cities: [(String, Int)] { ranked { $0.city } }

    /// Nights per month of the year, counted on the night's own date.
    var monthsOfYear: [Int] {
        var counts = Array(repeating: 0, count: 12)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        for b in stays {
            let first = firstNight(b)
            for night in 0..<nights(b) {
                let date = Date(timeIntervalSince1970: Double(first + night) * 86400)
                counts[utc.component(.month, from: date) - 1] += 1
            }
        }
        return counts
    }

    func count(_ kind: TravelBooking.Kind) -> Int { rides.filter { $0.kind == kind }.count }
    var carDays: Int { rides.filter { $0.kind == .car }.reduce(0) { $0 + max(1, nights($1)) } }

    func days(_ t: Trip) -> Int {
        let first = max(t.firstDay, yearRange?.lowerBound ?? .min)
        let last = min(t.lastDay, cutoff ?? .max, yearRange.map { $0.upperBound - 1 } ?? .max)
        return max(0, last - first + 1)
    }
    var longestTrip: Trip? { trips.max { days($0) < days($1) } }
}

// MARK: - The screen

struct StatsView: View {
    @Environment(FlightStore.self) private var store
    @State private var year: Int? = nil
    @State private var includeUpcoming = false
    @State private var showStays = false
    @State private var listing = false
    @State private var editing: TravelBooking?
    @State private var reviewing: YearReviewData?

    private var calendar: Calendar { YearReview.calendar }
    private var today: Int { TripDay.today }

    private var years: [Int] {
        var years = Set(store.flights.filter { $0.normalizedStatus != .canceled }.map { YearReview.year(of: $0) })
        for trip in TripStore.shared.trips {
            let first = calendar.component(.year, from: trip.startDay)
            let last = calendar.component(.year, from: trip.endDay)
            if first <= last { years.formUnion(first...last) }
        }
        return years.filter { $0 > 1970 }.sorted(by: >)
    }

    private var stats: FlightStats {
        var base = (includeUpcoming ? store.flights : store.past).filter { $0.normalizedStatus != .canceled }
        if let year { base = base.filter { YearReview.year(of: $0) == year } }
        return FlightStats(flights: base)
    }

    /// The review of a whole year, when one is on offer (see `YearReview.offered`) and that year has something to show.
    private var review: YearReviewData? {
        guard let offered = YearReview.offered(selected: year) else { return nil }
        let data = YearReviewData.make(year: offered, flights: store.flights)
        return data.hasContent ? data : nil
    }

    private var stayStats: StayStats {
        StayStats.inTrips(year: year, cutoff: includeUpcoming ? nil : today)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header
                if let review { YearReviewBanner(year: review.year) { reviewing = review } }
                if showStays { stayBoard(stayStats) } else { flightBoard(stats) }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(Board.bg.ignoresSafeArea())
        .sheet(item: $editing) { BookingEditor(booking: $0) }
        .fullScreenCover(item: $reviewing) { YearReviewView(data: $0).preferredColorScheme(.dark) }
    }

    /// Every stay that is counted, to open and correct or delete.
    private func counted(_ s: StayStats) -> some View {
        BoardSection(String(localized: "Was gezählt wird")) {
            Text(verbatim: String(localized: "Gezählt werden nur Unterkünfte und Fahrten, die in einer deiner Reisen liegen. Tippe einen Eintrag an, um ihn zu ändern oder zu löschen."))
                .font(Board.mono(11)).foregroundStyle(Board.dim).padding(.bottom, 8)
            Button { listing.toggle() } label: {
                BoardRow(label: listing ? String(localized: "Liste ausblenden") : String(localized: "Liste anzeigen"), value: String(s.stays.count + s.rides.count))
            }
            .buttonStyle(.plain)
            if listing {
                ForEach((s.stays + s.rides).sorted { $0.start > $1.start }) { b in
                    Button { editing = b } label: {
                        BoardRow(label: b.name, value: b.startDay.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits)),
                                 note: [b.kind.label, b.city].filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: String(localized: "Statistik")).font(Board.mono(15, .semibold)).tracking(4).textCase(.uppercase).foregroundStyle(Board.accent)
            HStack(spacing: 0) {
                tab(String(localized: "Flüge"), selected: !showStays) { showStays = false }
                tab(String(localized: "Unterwegs"), selected: showStays) { showStays = true }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Board.rule, lineWidth: 1))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chip(String(localized: "Gesamt"), selected: year == nil) { year = nil }
                    ForEach(years, id: \.self) { y in chip(String(y), selected: year == y) { year = y } }
                }
            }
            Button { includeUpcoming.toggle() } label: {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2).fill(includeUpcoming ? Board.accent : Board.cell).frame(width: 12, height: 12)
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Board.dim, lineWidth: 1))
                    Text(verbatim: String(localized: "Geplante mitzählen")).font(Board.mono(12)).textCase(.uppercase)
                        .foregroundStyle(includeUpcoming ? Board.fg : Board.dim)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).font(Board.mono(13, .semibold)).tracking(2).textCase(.uppercase)
                .foregroundStyle(selected ? Board.bg : Board.dim)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(selected ? Board.accent : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).font(Board.mono(12, .medium)).textCase(.uppercase)
                .foregroundStyle(selected ? Board.accent : Board.dim)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(selected ? Board.accent : Board.rule, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func empty(_ text: String) -> some View {
        Text(verbatim: text).font(Board.mono(13)).foregroundStyle(Board.dim).padding(.vertical, 40).frame(maxWidth: .infinity)
    }

    private func average(_ sum: Int, _ count: Int) -> String { (Double(sum) / Double(max(count, 1))).formatted(.number.precision(.fractionLength(1))) }
    private func percent(_ part: Int, of whole: Int) -> String { whole > 0 ? "\(part * 100 / whole) %" : "–" }
    private func airport(_ e: FlightEndpoint) -> String { "\(e.code) · \(e.displayCity)" }

    // MARK: Flights

    @ViewBuilder
    private func flightBoard(_ s: FlightStats) -> some View {
        if s.count == 0 {
            empty(String(localized: "Sobald du Flüge hinzugefügt hast, erscheinen hier deine Zahlen."))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                FlapNumber(text: String(s.count))
                Text(verbatim: String(localized: "Flüge")).font(Board.mono(11)).tracking(3).textCase(.uppercase).foregroundStyle(Board.dim)
            }
        }
        ScratchMap(flights: s.flights, stays: stayStats.campNights)
        if s.count > 0 {
            distance(s)
            records(s)
            countries(s)
            habits(s)
            favourites(s)
            punctuality(s)
            aircraft(s)
            BoardSection(String(localized: "Rückblick")) { ReviewShare(stats: s, title: reviewTitle) }
        }
    }

    private var reviewTitle: String {
        year.map { String(localized: "Mein Flugjahr \(String($0))") } ?? String(localized: "Meine Flüge")
    }

    private func distance(_ s: FlightStats) -> some View {
        BoardSection(String(localized: "Strecke")) {
            BoardRow(label: String(localized: "Distanz"), value: Fmt.km(s.distance))
            BoardRow(label: String(localized: "In der Luft"), value: Fmt.countdown(Double(s.minutes) * 60))
            BoardRow(label: String(localized: "Um die Erde"), value: (s.distance / 40_075).formatted(.number.precision(.fractionLength(1))) + " ×")
            BoardRow(label: String(localized: "Weg zum Mond"), value: String(format: "%.0f %%", s.distance / 384_400 * 100))
        }
    }

    private func records(_ s: FlightStats) -> some View {
        BoardSection(String(localized: "Rekorde")) {
            if let f = s.longest, let km = f.computedDistanceKm {
                BoardRow(label: String(localized: "Längster Flug"), value: "\(f.departure.code)–\(f.arrival.code)", note: Fmt.km(km))
            }
            if let f = s.shortest, let km = f.computedDistanceKm, f.id != s.longest?.id {
                BoardRow(label: String(localized: "Kürzester Flug"), value: "\(f.departure.code)–\(f.arrival.code)", note: Fmt.km(km))
            }
            if let e = s.north { BoardRow(label: String(localized: "Nördlichster"), value: airport(e)) }
            if let e = s.south { BoardRow(label: String(localized: "Südlichster"), value: airport(e)) }
            if let e = s.east { BoardRow(label: String(localized: "Östlichster"), value: airport(e)) }
            if let e = s.west { BoardRow(label: String(localized: "Westlichster"), value: airport(e)) }
            if let d = s.busiestDay {
                BoardRow(label: String(localized: "Meiste Flüge an einem Tag"), value: String(d.count), note: d.day)
            }
            if let worst = s.arrivalDelays.max(by: { $0.minutes < $1.minutes }), worst.minutes >= 15 {
                BoardRow(label: String(localized: "Grösste Verspätung"), value: "+" + Fmt.duration(worst.minutes),
                         note: "\(worst.flight.number) · \(worst.flight.departure.code)–\(worst.flight.arrival.code)")
            }
        }
    }

    /// Countries of this selection that no earlier flight had reached (only when a year is chosen).
    private func newCountries(_ s: FlightStats) -> [String] {
        guard let year else { return [] }
        let before = FlightStats(flights: store.flights.filter {
            let theirs = YearReview.year(of: $0)       // a date that cannot be read belongs to no year
            return $0.normalizedStatus != .canceled && theirs > 1970 && theirs < year
        }).countries
        return s.countries.subtracting(before).sorted()
    }

    private func countries(_ s: FlightStats) -> some View {
        let codes = s.countries.sorted()
        let fresh = newCountries(s)
        return BoardSection(String(localized: "\(codes.count) Länder")) {
            Stamps(codes: codes)
            BoardRow(label: String(localized: "Flughäfen"), value: String(s.airports.count))
            if !fresh.isEmpty {
                BoardRow(label: String(localized: "Neu in diesem Jahr"), value: String(fresh.count), note: fresh.joined(separator: " "))
            }
        }
    }

    private func habits(_ s: FlightStats) -> some View {
        let days = s.weekdays
        let parts = s.dayParts
        let timed = parts.reduce(0, +)
        let names = [String(localized: "Morgens (5–9 Uhr)"), String(localized: "Tagsüber (9–17 Uhr)"),
                     String(localized: "Abends (17–22 Uhr)"), String(localized: "Nachts (22–5 Uhr)")]
        return BoardSection(String(localized: "Gewohnheiten")) {
            if let best = days.indices.max(by: { days[$0] < days[$1] }), days[best] > 0 {
                BoardRow(label: String(localized: "Liebster Wochentag"), value: calendar.weekdaySymbols[best], note: percent(days[best], of: days.reduce(0, +)))
            }
            if timed > 0 {
                ForEach(0..<4, id: \.self) { i in BoardRow(label: names[i], value: percent(parts[i], of: timed)) }
            }
            Text(verbatim: String(localized: "Flüge pro Monat")).font(Board.mono(11)).tracking(1).textCase(.uppercase).foregroundStyle(Board.dim).padding(.vertical, 8)
            MonthLamps(values: s.monthsOfYear)
        }
    }

    private func favourites(_ s: FlightStats) -> some View {
        let airlines = s.top { [$0.airlineName] }
        let airports = s.top { [$0.departure.iata ?? $0.departure.icao, $0.arrival.iata ?? $0.arrival.icao] }
        let routes = s.top { $0.departure.code == "???" || $0.arrival.code == "???" ? [] : ["\($0.departure.code)–\($0.arrival.code)"] }
        return BoardSection(String(localized: "Am häufigsten")) {
            if !airlines.isEmpty { BoardRanking(title: String(localized: "Airlines"), items: airlines) }
            if !airports.isEmpty { BoardRanking(title: String(localized: "Flughäfen"), items: airports) }
            if !routes.isEmpty { BoardRanking(title: String(localized: "Strecken"), items: routes) }
        }
    }

    /// The airline with the best share of arrivals less than 15 minutes late, among those flown at least three times.
    private func mostPunctual(_ delays: [(flight: Flight, minutes: Int)]) -> (name: String, share: Int)? {
        var groups: [String: [Int]] = [:]
        for d in delays { if let name = d.flight.airlineName ?? d.flight.airlineIata { groups[name, default: []].append(d.minutes) } }
        let rows = groups.filter { $0.value.count >= 3 }.map { (name: $0.key, share: $0.value.filter { $0 < 15 }.count * 100 / $0.value.count) }
        return rows.max { $0.share == $1.share ? $0.name > $1.name : $0.share < $1.share }
    }

    @ViewBuilder
    private func punctuality(_ s: FlightStats) -> some View {
        let delays = s.arrivalDelays
        if !delays.isEmpty {
            let onTime = delays.filter { $0.minutes < 15 }.count
            let lost = delays.reduce(0) { $0 + max(0, $1.minutes) }
            BoardSection(String(localized: "Pünktlichkeit")) {
                BoardRow(label: String(localized: "Pünktlich angekommen"), value: percent(onTime, of: delays.count),
                         note: String(localized: "Weniger als 15 Min. zu spät · \(delays.count) Flüge mit bekannten Zeiten"))
                BoardRow(label: String(localized: "Durch Verspätung verloren"), value: Fmt.duration(lost))
                if let best = mostPunctual(delays) {
                    BoardRow(label: String(localized: "Pünktlichste Airline"), value: best.name, note: "\(best.share) %")
                }
            }
        }
    }

    @ViewBuilder
    private func aircraft(_ s: FlightStats) -> some View {
        let types = s.aircraftTypes
        if !types.isEmpty {
            let repeats = s.repeatedAircraft
            BoardSection(String(localized: "Flugzeuge")) {
                BoardRow(label: String(localized: "Verschiedene Typen"), value: String(s.typeCount))
                if let first = repeats.first {
                    BoardRow(label: String(localized: "Dasselbe Flugzeug mehrmals"), value: String(repeats.count),
                             note: String(localized: "Am häufigsten \(first.0) (\(first.1)×)"))
                }
                BoardRanking(title: String(localized: "Typen"), items: types)
            }
        }
    }

    // MARK: Stays

    /// Share of the chosen year spent away – of the days gone by so far in the running year.
    private func shareOfYear(_ nights: Int) -> String? {
        guard let year else { return nil }
        let range = YearReview.days(in: year)
        let days = includeUpcoming ? range.count : min(range.upperBound, today) - range.lowerBound
        return days > 0 ? "\(min(100, nights * 100 / days)) %" : nil
    }

    @ViewBuilder
    private func stayBoard(_ s: StayStats) -> some View {
        if s.stays.isEmpty && s.rides.isEmpty && s.trips.isEmpty {
            empty(String(localized: "Sobald Unterkünfte oder Reisen eingetragen sind, erscheinen hier deine Zahlen."))
        } else {
            let nights = s.totalNights
            VStack(alignment: .leading, spacing: 8) {
                FlapNumber(text: String(nights))
                Text(verbatim: String(localized: "Nächte auswärts")).font(Board.mono(11)).tracking(3).textCase(.uppercase).foregroundStyle(Board.dim)
            }
            let spots = s.stays.compactMap { b -> CLLocationCoordinate2D? in
                guard let lat = b.lat, let lon = b.lon else { return nil }
                return CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
            if !spots.isEmpty {
                DotWorldMap(lit: s.campCountries, places: spots).frame(height: 240)
            }
            if !s.stays.isEmpty {
                BoardSection(String(localized: "Unterkünfte")) {
                    BoardRow(label: String(localized: "Anzahl"), value: String(s.stays.count))
                    if let share = shareOfYear(nights) { BoardRow(label: String(localized: "Anteil des Jahres"), value: share) }
                    BoardRow(label: String(localized: "Im Schnitt"), value: String(localized: "\(average(nights, s.stays.count)) Nächte"))
                    if let b = s.longest, s.nights(b) > 0 {
                        BoardRow(label: String(localized: "Längster Aufenthalt"), value: String(localized: "\(s.nights(b)) Nächte"),
                                 note: [b.name, b.city].filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                    Text(verbatim: String(localized: "Nächte pro Monat")).font(Board.mono(11)).tracking(1).textCase(.uppercase).foregroundStyle(Board.dim).padding(.vertical, 8)
                    MonthLamps(values: s.monthsOfYear)
                }
                let providers = s.providers(other: String(localized: "Sonstige"))
                if !providers.isEmpty {
                    BoardSection(String(localized: "Wo gebucht")) { BoardRanking(title: String(localized: "Nächte"), items: Array(providers.prefix(6))) }
                }
                let cities = s.cities
                if !cities.isEmpty {
                    BoardSection(String(localized: "\(cities.count) Städte")) { BoardRanking(title: String(localized: "Nächte"), items: Array(cities.prefix(6))) }
                }
            }
            if !s.campNights.isEmpty {
                let drives = s.drives
                BoardSection(String(localized: "Mit dem Camper")) {
                    ForEach(CampKind.allCases) { kind in
                        if s.nights(of: kind) > 0 { BoardRow(label: kind.label, value: String(localized: "\(s.nights(of: kind)) Nächte")) }
                    }
                    if !s.campCountries.isEmpty {
                        BoardRow(label: String(localized: "Länder"), value: String(s.campCountries.count), note: s.campCountries.sorted().joined(separator: " "))
                    }
                    if !drives.isEmpty {
                        BoardRow(label: String(localized: "Gefahren"), value: Fmt.km(drives.reduce(0, +)),
                                 note: String(localized: "Von Platz zu Platz, wie die Karte die Strecke legt"))
                        BoardRow(label: String(localized: "Längste Etappe"), value: Fmt.km(drives.max() ?? 0))
                        BoardRow(label: String(localized: "Etappe im Schnitt"), value: Fmt.km(drives.reduce(0, +) / Double(drives.count)))
                    }
                }
            }
            if !s.trips.isEmpty {
                BoardSection(String(localized: "Reisen")) {
                    BoardRow(label: String(localized: "Anzahl"), value: String(s.trips.count))
                    if let t = s.longestTrip {
                        BoardRow(label: String(localized: "Längste Reise"), value: String(localized: "\(s.days(t)) Tage"), note: t.name)
                    }
                }
            }
            if !s.rides.isEmpty {
                BoardSection(String(localized: "Am Boden")) {
                    if s.count(.train) > 0 { BoardRow(label: String(localized: "Zugfahrten"), value: String(s.count(.train))) }
                    if s.count(.bus) > 0 { BoardRow(label: String(localized: "Busfahrten"), value: String(s.count(.bus))) }
                    if s.count(.ferry) > 0 { BoardRow(label: String(localized: "Fähren"), value: String(s.count(.ferry))) }
                    if s.count(.car) > 0 { BoardRow(label: String(localized: "Mietwagentage"), value: String(s.carDays)) }
                }
            }
            counted(s)
        }
    }
}
