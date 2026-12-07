import SwiftUI
import CoreLocation

// MARK: - The year in review: cards to tap through, each one a picture to share

enum YearReview {
    /// The year a flight belongs to: the year at the departure airport on the day it leaves – not the year on the
    /// phone, which is already (or still) another one for a flight around New Year far from home.
    static func year(of flight: Flight) -> Int {
        // Without times the day is all there is, and it is written down as the day at the departure airport: the
        // year is read off it as it stands.
        if flight.departure.scheduled == nil, flight.departure.best == nil, flight.date.count == 10,
           let written = Int(flight.date.prefix(4)) { return written }
        var cal = calendar
        cal.timeZone = flight.departure.tz
        return cal.component(.year, from: flight.sortDate)
    }

    /// Years and months are counted the way the dates of flights are written – 2026, January to December – whatever
    /// calendar the phone itself shows. The names of months and weekdays stay in the phone's language.
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale.current
        return cal
    }

    /// The year whose review is on offer. A year that is over: whenever it is picked. The running year: from
    /// 1 December on, with everything still planned counted in. In January the year that has just ended is offered
    /// without picking it.
    static func offered(selected: Int?, now: Date = Date(), calendar: Calendar = YearReview.calendar) -> Int? {
        let this = calendar.component(.year, from: now), month = calendar.component(.month, from: now)
        if let selected {
            if selected < this { return selected }
            return selected == this && month == 12 ? this : nil
        }
        if month == 12 { return this }
        return month == 1 ? this - 1 : nil
    }

    enum Card: Int, CaseIterable, Identifiable {
        case intro, flights, distance, map, countries, records, favourites, punctual, ground, summary

        var id: Int { rawValue }

        /// Every card has its own colour; the board behind it stays the same.
        var tint: Color {
            switch self {
            case .intro, .map, .summary: Board.accent
            case .flights, .punctual: Color(red: 1.0, green: 0.74, blue: 0.27)
            case .distance, .ground: Color(red: 0.31, green: 0.86, blue: 0.73)
            case .countries: Color(red: 1.0, green: 0.47, blue: 0.56)
            case .records: Color(red: 0.69, green: 0.56, blue: 1.0)
            case .favourites: Color(red: 0.6, green: 0.88, blue: 0.42)
            }
        }
    }
}

/// What the cards show, worked out once when the review is opened. Flights and nights that are still planned count
/// like the ones already behind: the review is about the whole year. Cancelled flights never count.
struct YearReviewData: Identifiable {
    typealias Top = (name: String, count: Int)

    let year: Int
    /// The flights of the year, in the order they are flown
    let flights: FlightStats
    /// How many of them are still to come
    let planned: Int
    /// Countries reached by flight this year and in no year before (empty when there is no year before)
    let fresh: [String]
    let stays: StayStats
    let topAirline: Top?
    let topAirport: Top?
    let topRoute: Top?
    let topType: Top?
    /// The cards there is something to say on, in their order
    let cards: [YearReview.Card]

    var id: Int { year }
    var nights: Int { stays.totalNights }
    var hasContent: Bool { flights.count > 0 || nights > 0 }
    var first: Flight? { flights.flights.first }
    var last: Flight? { flights.flights.count > 1 ? flights.flights.last : nil }

    /// Share of the year's days spent away, in percent.
    var nightsShare: Int? {
        let cal = YearReview.calendar
        guard nights > 0, let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1)) else { return nil }
        let days = Int((end.timeIntervalSince(start) / 86400).rounded())
        return days > 0 ? min(100, nights * 100 / days) : nil
    }

    @MainActor
    static func make(year: Int, flights all: [Flight]) -> YearReviewData {
        let valid = all.filter { $0.normalizedStatus != .canceled }
        let mine = valid.filter { YearReview.year(of: $0) == year }.sorted { $0.sortDate < $1.sortDate }
        // a flight whose date cannot be read belongs to no year, so not to an earlier one either
        let earlier = valid.filter { let theirs = YearReview.year(of: $0); return theirs > 1970 && theirs < year }
        let stats = FlightStats(flights: mine)
        let fresh = earlier.isEmpty ? [] : stats.countries.subtracting(FlightStats(flights: earlier).countries).sorted()

        // stays, rides and trips as the statistics count them: only what lies within one of the trips
        let cal = YearReview.calendar
        var seen: Set<UUID> = []
        let booked = TripStore.shared.trips.flatMap { BookingStore.shared.bookings(for: $0) }
            .filter { !$0.cancelled && seen.insert($0.id).inserted }
            .filter { cal.component(.year, from: $0.startDay) == year }
        let trips = TripStore.shared.trips.filter { cal.component(.year, from: $0.startDay) == year }
        let stays = StayStats(stays: booked.filter { $0.kind == .hotel },
                              rides: booked.filter { $0.kind != .hotel && $0.kind != .activity && $0.kind != .other },
                              trips: trips, cutoff: nil)

        func top(_ list: [(String, Int)]) -> Top? { list.first.map { (name: $0.0, count: $0.1) } }
        let airline = top(stats.top({ [$0.airlineName] }, limit: 1))
        let airport = top(stats.top({ [$0.departure.iata ?? $0.departure.icao, $0.arrival.iata ?? $0.arrival.icao] }, limit: 1))
        let route = top(stats.top({ $0.departure.code == "???" || $0.arrival.code == "???" ? [] : ["\($0.departure.code)–\($0.arrival.code)"] }, limit: 1))
        let plane = top(stats.top({ [$0.aircraftModel] }, limit: 1))

        let timed = stats.arrivalDelays.count
        let drawn = !DotWorldMap.routes(mine).isEmpty
        func has(_ card: YearReview.Card) -> Bool {
            switch card {
            case .intro, .summary: return true
            case .flights: return stats.count > 0
            case .distance: return stats.distance > 0
            case .map: return drawn
            case .countries: return !stats.countries.isEmpty
            case .records: return stats.longest?.computedDistanceKm != nil
            case .favourites: return airline != nil || airport != nil
            case .punctual: return timed >= 3
            case .ground: return stays.totalNights > 0
            }
        }
        return YearReviewData(year: year, flights: stats, planned: mine.filter { !$0.isPast }.count, fresh: fresh, stays: stays,
                              topAirline: airline, topAirport: airport, topRoute: route, topType: plane,
                              cards: YearReview.Card.allCases.filter(has))
    }
}

// MARK: - The entry in the statistics

struct YearReviewBanner: View {
    let year: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: String(localized: "Dein Reisejahr \(String(year))"))
                        .font(Board.mono(17, .bold)).textCase(.uppercase).foregroundStyle(Board.bg)
                    Text(verbatim: String(localized: "Der Jahresrückblick zum Durchtippen"))
                        .font(Board.mono(11, .medium)).foregroundStyle(Board.bg.opacity(0.75))
                }
                Spacer(minLength: 8)
                Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Board.bg)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Board.accent, YearReview.Card.records.tint], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The review itself

/// The cards one after the other, full screen. A tap on the right goes on, a tap on the left goes back; wiping
/// sideways does the same, wiping down closes.
struct YearReviewView: View {
    let data: YearReviewData
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var grid: DotGrid?
    @State private var shared: SharedFile?

    private var card: YearReview.Card { data.cards[min(max(index, 0), data.cards.count - 1)] }

    var body: some View {
        VStack(spacing: 14) {
            top
            GeometryReader { geo in stage(geo.size) }
            shareButton
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
        .background(Board.bg.ignoresSafeArea())
        .gesture(DragGesture(minimumDistance: 40).onEnded { wiped($0.translation) })
        .sensoryFeedback(.selection, trigger: index)
        .task { if grid == nil { grid = await DotGrid.load() } }
        .sheet(item: $shared) { file in
            ShareSheet(items: [file.url]).presentationDetents([.medium, .large])
        }
    }

    /// Where one is in the row of cards, and the way out.
    private var top: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Array(data.cards.enumerated()), id: \.offset) { pair in
                    Capsule().fill(pair.offset <= index ? Board.fg : Board.rule).frame(height: 3)
                }
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Board.fg)
                    .frame(width: 34, height: 34)
                    .background(Board.cell, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: String(localized: "Schliessen")))
        }
    }

    /// The card, scaled so that all of it fits, with the two halves to tap on above it.
    private func stage(_ size: CGSize) -> some View {
        let scale = min(size.width / YearReviewCard.size.width, size.height / YearReviewCard.size.height)
        return ZStack {
            YearReviewCard(card: card, data: data, grid: grid, live: true)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .scaleEffect(max(scale, 0.01))
                .id(card)
                .transition(.opacity)
                .allowsHitTesting(false)
            HStack(spacing: 0) {
                zone(String(localized: "Zurück"), by: -1).frame(width: size.width * 0.32)
                zone(String(localized: "Weiter"), by: 1)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// A part of the card to tap on: nothing to see, but a button for VoiceOver.
    private func zone(_ label: String, by: Int) -> some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture { step(by) }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { step(by) }
    }

    private var shareButton: some View {
        Button { share() } label: {
            Label(String(localized: "Als Bild teilen"), systemImage: "square.and.arrow.up")
                .font(Board.mono(13, .semibold)).textCase(.uppercase)
                .foregroundStyle(Board.bg)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(card.tint, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func step(_ by: Int) {
        let next = index + by
        guard next >= 0, next < data.cards.count else { return }
        withAnimation(.easeInOut(duration: 0.25)) { index = next }
    }

    private func wiped(_ way: CGSize) {
        if abs(way.width) > abs(way.height) {
            step(way.width < 0 ? 1 : -1)
        } else if way.height > 90 {
            dismiss()
        }
    }

    /// The card that is showing, as a picture in the format of a phone screen (1080 × 1920).
    @MainActor
    private func share() {
        let renderer = ImageRenderer(content: YearReviewCard(card: card, data: data, grid: grid))
        renderer.scale = 3
        guard let image = renderer.uiImage, let png = image.pngData() else { return }
        let url = FileManager.default.temporaryDirectory.appending(path: "Awaymate-\(data.year)-\(card.rawValue + 1).png")
        if (try? png.write(to: url)) != nil { shared = SharedFile(url: url) }
    }
}

/// One card, always laid out at the same size: on screen it is scaled to fit, and the picture to share is made of
/// it as it is.
struct YearReviewCard: View {
    static let size = CGSize(width: 360, height: 640)

    let card: YearReview.Card
    let data: YearReviewData
    var grid: DotGrid? = nil
    /// On screen the parts come in one after the other; the picture to share shows all of them.
    var live = false

    private var tint: Color { card.tint }
    private var stats: FlightStats { data.flights }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(Board.mono(13, .semibold)).tracking(3).textCase(.uppercase).foregroundStyle(tint)
                .modifier(ReviewReveal(step: 0, live: live))
            content.padding(.top, 22)
            Spacer(minLength: 0)
            HStack {
                Text(verbatim: "AWAYMATE")
                Spacer()
                Text(verbatim: String(data.year))
            }
            .font(Board.mono(10)).tracking(4).foregroundStyle(Board.dim)
        }
        .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 24)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(backdrop)
    }

    private var title: String {
        switch card {
        case .intro: String(localized: "Dein Reisejahr")
        case .flights: String(localized: "Flüge")
        case .distance: String(localized: "Strecke")
        case .map: String(localized: "Deine Strecken")
        case .countries: String(localized: "Länder")
        case .records: String(localized: "Rekorde")
        case .favourites: String(localized: "Am häufigsten")
        case .punctual: String(localized: "Pünktlichkeit")
        case .ground: String(localized: "Unterwegs")
        case .summary: String(localized: "Mein Reisejahr \(String(data.year))")
        }
    }

    /// The dark board with a glow in the card's colour, from a different corner on each card.
    private var backdrop: some View {
        let corners: [UnitPoint] = [.topTrailing, .topLeading, .bottomTrailing]
        return ZStack {
            Board.bg
            RadialGradient(colors: [tint.opacity(0.36), tint.opacity(0)], center: corners[card.rawValue % corners.count],
                           startRadius: 0, endRadius: 420)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch card {
        case .intro: introCard
        case .flights: flightsCard
        case .distance: distanceCard
        case .map: mapCard
        case .countries: countriesCard
        case .records: recordsCard
        case .favourites: favouritesCard
        case .punctual: punctualCard
        case .ground: groundCard
        case .summary: summaryCard
        }
    }

    // MARK: Parts every card is made of

    private func flap(_ text: String, size: CGFloat = 58) -> some View {
        FlapNumber(text: text, size: size, tint: tint).modifier(ReviewReveal(step: 1, live: live))
    }

    private func hero(_ text: String) -> some View {
        Text(verbatim: text).font(Board.mono(48, .bold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.35)
            .modifier(ReviewReveal(step: 1, live: live))
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text).font(Board.mono(11)).tracking(3).textCase(.uppercase).foregroundStyle(Board.dim)
            .padding(.top, 10)
            .modifier(ReviewReveal(step: 1, live: live))
    }

    private func small(_ text: String) -> some View {
        Text(verbatim: text).font(Board.mono(11)).foregroundStyle(Board.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ label: String, _ value: String, _ note: String? = nil) -> ReviewRow {
        ReviewRow(label: label, value: value, note: note, tint: tint)
    }

    private func rows<Rows: View>(@ViewBuilder _ list: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) { list() }
            .padding(.top, 24)
            .modifier(ReviewReveal(step: 2, live: live))
    }

    private func route(_ f: Flight) -> String { "\(f.departure.code)–\(f.arrival.code)" }
    private func place(_ e: FlightEndpoint) -> String { "\(e.code) · \(e.displayCity)" }
    private func times(_ count: Int) -> String { String(localized: "\(count)×") }
    private func days(_ count: Int) -> String { count == 1 ? String(localized: "1 Tag") : String(localized: "\(count) Tage") }
    private func nights(_ count: Int) -> String { count == 1 ? String(localized: "1 Nacht") : String(localized: "\(count) Nächte") }
    private func detail(_ f: Flight, _ km: Double) -> String {
        [Fmt.km(km), f.durationMinutes.map { Fmt.duration($0) }].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: The cards

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            flap(String(data.year), size: 62)
            Text(verbatim: String(localized: "Alles, was \(String(data.year)) auf deiner Abflugtafel stand."))
                .font(Board.mono(19, .semibold)).foregroundStyle(Board.fg).lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 30)
                .modifier(ReviewReveal(step: 2, live: live))
            rows {
                if let f = data.first { row(String(localized: "Erster Flug"), route(f), Fmt.day(f.sortDate, f.departure.tz)) }
                if let f = data.last { row(String(localized: "Letzter Flug"), route(f), Fmt.day(f.sortDate, f.departure.tz)) }
            }
            if live {
                small(String(localized: "Tippe rechts für die nächste Karte, links für die vorherige."))
                    .padding(.top, 22)
                    .modifier(ReviewReveal(step: 3, live: live))
            }
        }
    }

    private var flightsCard: some View {
        let months = stats.monthsOfYear
        let best = months.indices.max { months[$0] < months[$1] }
        let names = YearReview.calendar.standaloneMonthSymbols
        return VStack(alignment: .leading, spacing: 0) {
            flap(String(stats.count))
            rows {
                if data.planned > 0 {
                    row(String(localized: "Noch geplant"), String(data.planned), String(localized: "Zählt im Rückblick schon mit"))
                }
                if let best, months[best] > 0, best < names.count {
                    row(String(localized: "Stärkster Monat"), names[best], times(months[best]))
                }
                if let day = stats.busiestDay {
                    row(String(localized: "Meiste Flüge an einem Tag"), String(day.count), day.day)
                }
                Text(verbatim: String(localized: "Flüge pro Monat")).font(Board.mono(11)).tracking(1).textCase(.uppercase)
                    .foregroundStyle(Board.dim).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { BoardRule() }
                MonthLamps(values: months, tint: tint)
            }
        }
    }

    private var distanceCard: some View {
        let km = stats.distance
        let measured = stats.flights.filter { $0.computedDistanceKm != nil }.count
        return VStack(alignment: .leading, spacing: 0) {
            hero(Fmt.km(km))
            rows {
                row(String(localized: "Um die Erde"), (km / 40_075).formatted(.number.precision(.fractionLength(1))) + " ×")
                row(String(localized: "Weg zum Mond"), String(format: "%.0f %%", km / 384_400 * 100))
                row(String(localized: "In der Luft"), Fmt.countdown(Double(stats.minutes) * 60))
                if measured > 0 { row(String(localized: "Im Schnitt pro Flug"), Fmt.km(km / Double(measured))) }
            }
        }
    }

    private var mapCard: some View {
        let all = stats.flights
        let lines = DotWorldMap.routes(all)
        let visited = stats.countries.union(data.stays.stays.compactMap { $0.country?.uppercased() })
        let places = data.stays.stays.compactMap { b -> CLLocationCoordinate2D? in
            guard let lat = b.lat, let lon = b.lon else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return VStack(alignment: .leading, spacing: 0) {
            DotWorldMap(lit: visited, routes: lines, airports: DotWorldMap.airports(all), places: places, ready: grid)
                .frame(height: 330)
                .modifier(ReviewReveal(step: 1, live: live))
            rows {
                row(String(localized: "Strecken"), String(lines.count))
                row(String(localized: "Flughäfen"), String(stats.airports.count))
            }
        }
    }

    private var countriesCard: some View {
        let codes = stats.countries.sorted()
        let fresh = data.fresh
        let names = fresh.prefix(5).map { Countries.name($0) }.joined(separator: ", ") + (fresh.count > 5 ? " …" : "")
        return VStack(alignment: .leading, spacing: 0) {
            flap(String(codes.count))
            rows {
                Stamps(codes: codes, tint: tint)
                if !fresh.isEmpty { row(String(localized: "Neu in diesem Jahr"), String(fresh.count), names) }
                row(String(localized: "Kontinente"), String(localized: "\(stats.continentCount) von 6"))
            }
        }
    }

    private var recordsCard: some View {
        let longest = stats.longest
        let worst = stats.arrivalDelays.max { $0.minutes < $1.minutes }
        return VStack(alignment: .leading, spacing: 0) {
            if let f = longest, let km = f.computedDistanceKm {
                hero(route(f))
                caption(String(localized: "Längster Flug") + " · " + detail(f, km))
            }
            rows {
                if let f = stats.shortest, let km = f.computedDistanceKm, f.id != longest?.id {
                    row(String(localized: "Kürzester Flug"), route(f), detail(f, km))
                }
                if let e = stats.north { row(String(localized: "Nördlichster"), place(e)) }
                if let e = stats.south { row(String(localized: "Südlichster"), place(e)) }
                if let e = stats.east { row(String(localized: "Östlichster"), place(e)) }
                if let e = stats.west { row(String(localized: "Westlichster"), place(e)) }
                if let worst, worst.minutes >= 15 {
                    row(String(localized: "Grösste Verspätung"), "+" + Fmt.duration(worst.minutes),
                        "\(worst.flight.number) · \(route(worst.flight))")
                }
            }
        }
    }

    private var favouritesCard: some View {
        let days = stats.weekdays
        let day = days.indices.max { days[$0] < days[$1] }
        let names = YearReview.calendar.standaloneWeekdaySymbols
        return VStack(alignment: .leading, spacing: 0) {
            if let top = data.topAirline {
                hero(top.name)
                caption(String(localized: "Meistens mit") + " · " + times(top.count))
            }
            rows {
                if let top = data.topAirport { row(String(localized: "Flughafen"), top.name, times(top.count)) }
                if let top = data.topRoute { row(String(localized: "Flugstrecke"), top.name, times(top.count)) }
                if let top = data.topType { row(String(localized: "Flugzeug"), top.name, times(top.count)) }
                if let day, days[day] > 0, day < names.count { row(String(localized: "Liebster Wochentag"), names[day]) }
            }
        }
    }

    private var punctualCard: some View {
        let delays = stats.arrivalDelays
        let onTime = delays.filter { $0.minutes < 15 }.count
        let lost = delays.reduce(0) { $0 + max(0, $1.minutes) }
        let worst = delays.max { $0.minutes < $1.minutes }
        return VStack(alignment: .leading, spacing: 0) {
            hero("\(onTime * 100 / max(delays.count, 1)) %")
            caption(String(localized: "Pünktlich angekommen"))
            rows {
                row(String(localized: "Durch Verspätung verloren"), Fmt.duration(lost))
                if let worst, worst.minutes >= 15 {
                    row(String(localized: "Grösste Verspätung"), "+" + Fmt.duration(worst.minutes),
                        "\(worst.flight.number) · \(route(worst.flight))")
                }
                small(String(localized: "Weniger als 15 Min. zu spät · \(delays.count) Flüge mit bekannten Zeiten"))
                    .padding(.top, 12)
            }
        }
    }

    private var groundCard: some View {
        let s = data.stays
        let cities = s.cities.count
        let camp = s.campNights.reduce(0) { $0 + s.nights($1) }
        return VStack(alignment: .leading, spacing: 0) {
            flap(String(data.nights))
            caption(data.nights == 1 ? String(localized: "Nacht auswärts") : String(localized: "Nächte auswärts"))
            rows {
                if let share = data.nightsShare { row(String(localized: "Anteil des Jahres"), share > 0 ? "\(share) %" : "< 1 %") }
                if !s.trips.isEmpty { row(String(localized: "Reisen"), String(s.trips.count)) }
                if let t = s.longestTrip { row(String(localized: "Längste Reise"), days(s.days(t)), t.name) }
                if let b = s.longest, s.nights(b) > 0 {
                    row(String(localized: "Längster Aufenthalt"), nights(s.nights(b)),
                        [b.name, b.city].filter { !$0.isEmpty }.joined(separator: " · "))
                }
                if cities > 0 { row(String(localized: "Städte"), String(cities)) }
                if camp > 0 { row(String(localized: "Mit dem Camper"), nights(camp)) }
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if stats.count > 0 {
                flap(String(stats.count), size: 46)
                caption(stats.count == 1 ? String(localized: "Flug") : String(localized: "Flüge"))
            }
            rows {
                if stats.count > 0 {
                    row(String(localized: "Distanz"), Fmt.km(stats.distance))
                    row(String(localized: "In der Luft"), Fmt.countdown(Double(stats.minutes) * 60))
                    row(String(localized: "Länder"), String(stats.countries.count))
                    row(String(localized: "Flughäfen"), String(stats.airports.count))
                }
                if data.nights > 0 { row(String(localized: "Nächte auswärts"), String(data.nights)) }
                if !data.stays.trips.isEmpty { row(String(localized: "Reisen"), String(data.stays.trips.count)) }
                if let top = data.topAirline { row(String(localized: "Meistens mit"), top.name) }
            }
        }
    }
}

/// One fact on a card: what it is on the left, the value in the card's colour on the right, a line of detail below.
private struct ReviewRow: View {
    let label: String
    let value: String
    var note: String? = nil
    var tint: Color = Board.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: label).foregroundStyle(Board.dim)
                Spacer(minLength: 8)
                Text(verbatim: value).fontWeight(.semibold).foregroundStyle(tint).multilineTextAlignment(.trailing).lineLimit(2)
            }
            .textCase(.uppercase)
            if let note, !note.isEmpty {
                Text(verbatim: note).font(Board.mono(11)).foregroundStyle(Board.dim).lineLimit(2)
            }
        }
        .font(Board.mono(14))
        .padding(.vertical, 10)
        .overlay(alignment: .top) { BoardRule() }
    }
}

/// Lets a part of a card come in a moment after the card itself. A picture to share is not `live` and shows
/// everything from the start.
private struct ReviewReveal: ViewModifier {
    let step: Int
    let live: Bool
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || !live ? 1 : 0)
            .offset(y: shown || !live ? 0 : 12)
            .onAppear {
                guard live, !shown else { return }
                withAnimation(.easeOut(duration: 0.4).delay(0.1 + Double(step) * 0.14)) { shown = true }
            }
    }
}
