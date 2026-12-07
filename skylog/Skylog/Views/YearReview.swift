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
        case intro, flights, distance, compare, map, air, countries, clock, records, odd, favourites, punctual, carbon, ground, persona, summary

        var id: Int { rawValue }

        /// Every card has its own colour; the board behind it stays the same.
        var tint: Color {
            switch self {
            case .intro, .map, .summary: Board.accent
            case .flights, .punctual, .odd: Color(red: 1.0, green: 0.74, blue: 0.27)
            case .distance, .ground, .compare: Color(red: 0.31, green: 0.86, blue: 0.73)
            case .countries, .persona: Color(red: 1.0, green: 0.47, blue: 0.56)
            case .records, .clock: Color(red: 0.69, green: 0.56, blue: 1.0)
            case .favourites, .carbon: Color(red: 0.6, green: 0.88, blue: 0.42)
            case .air: Color(red: 0.45, green: 0.75, blue: 1.0)
            }
        }
    }
}

/// The year told in comparisons and oddities: rounded, rough, for the fun of it.
struct YearFun {
    typealias Moment = (flight: Flight, minute: Int, at: Date)

    let km: Double
    let minutes: Int
    /// CO₂ only, one seat in economy – a rough figure, said as such on the card
    let carbonKg: Double
    /// Hours the clock was put forward and back, flight by flight
    let forward: Int
    let back: Int
    let jump: (flight: Flight, hours: Int)?
    /// Departures by the clock at the airport; the day begins at 03:00, so a flight at 01:30 is a late one
    let earliest: Moment?
    let latest: Moment?
    let timed: Int
    let before7: Int
    let night: Int
    let weekend: Int
    let unlucky: Int
    /// Flights of 4000 km and more, and of less than 800 km
    let long: Int
    let short: Int
    /// The longest time without a flight
    let gap: (days: Int, from: Date, to: Date)?
    /// Which of several lines a card says: the same every time the review of this year is opened
    let seed: Int

    init(flights: [Flight], year: Int) {
        var cal = YearReview.calendar
        var kg = 0.0, fwd = 0.0, bck = 0.0
        var far = 0, near = 0, early = 0, late = 0, free = 0, bad = 0
        var moments: [Moment] = []
        var biggest: (flight: Flight, hours: Int)?
        for f in flights {
            if let d = f.computedDistanceKm {
                kg += d * (d < 1500 ? 0.14 : 0.10)
                if d >= 4000 { far += 1 }
                if d < 800 { near += 1 }
            }
            // (an airport without a known time zone would be taken for the phone's own)
            if f.departure.timeZone != nil, f.arrival.timeZone != nil {
                let at = f.sortDate
                let shift = Double(f.arrival.tz.secondsFromGMT(for: at) - f.departure.tz.secondsFromGMT(for: at)) / 3600
                if shift > 0 { fwd += shift } else { bck -= shift }
                let whole = Int(shift.rounded())
                if whole != 0, abs(whole) > abs(biggest?.hours ?? 0) { biggest = (flight: f, hours: whole) }
            }
            if let at = f.departure.scheduled ?? f.departure.best, f.departure.timeZone != nil {
                cal.timeZone = f.departure.tz
                let c = cal.dateComponents([.hour, .minute, .weekday, .day], from: at)
                let minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                moments.append((flight: f, minute: minute, at: at))
                if minute >= 3 * 60, minute < 7 * 60 { early += 1 }
                if minute >= 22 * 60 || minute < 3 * 60 { late += 1 }
                if c.weekday == 1 || c.weekday == 7 { free += 1 }
                if c.weekday == 6, c.day == 13 { bad += 1 }
            }
        }
        func order(_ m: Moment) -> Int { (m.minute + 21 * 60) % 1440 }
        let first = moments.min { order($0) < order($1) }
        let last = moments.max { order($0) < order($1) }
        let apart = moments.count >= 2 && first?.flight.id != last?.flight.id
        let dated = flights.map(\.sortDate).filter { $0.timeIntervalSince1970 > 86400 * 366 }.sorted()
        var widest: (days: Int, from: Date, to: Date)?
        for (a, b) in zip(dated, dated.dropFirst()) {
            let days = Int(b.timeIntervalSince(a) / 86400)
            if days >= 7, days > (widest?.days ?? 0) { widest = (days: days, from: a, to: b) }
        }
        km = flights.compactMap(\.computedDistanceKm).reduce(0, +)
        minutes = FlightStats(flights: flights).minutes
        carbonKg = kg
        forward = Int(fwd.rounded())
        back = Int(bck.rounded())
        jump = biggest
        earliest = apart ? first : nil
        latest = apart ? last : nil
        timed = moments.count
        before7 = early
        night = late
        weekend = free
        unlucky = bad
        long = far
        short = near
        gap = widest
        seed = year &* 31 &+ flights.count
    }

    func pick(_ lines: [String], _ salt: Int = 0) -> String {
        lines.isEmpty ? "" : lines[abs((seed &+ salt) % lines.count)]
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
    let fun: YearFun
    /// The cards there is something to say on, in their order
    let cards: [YearReview.Card]

    var id: Int { year }
    var nights: Int { stays.totalNights }
    var hasContent: Bool { flights.count > 0 || nights > 0 }
    var first: Flight? { flights.flights.first }
    var last: Flight? { flights.flights.count > 1 ? flights.flights.last : nil }

    /// What kind of traveller the year shows: the trait that stands out most, or else how much was flown.
    enum Persona { case early, night, weekend, longHaul, hopper, loyal, explorer, frequent, regular, easy }
    var persona: Persona {
        let all = Double(max(flights.count, 1)), known = Double(max(fun.timed, 1))
        var scores: [(kind: Persona, score: Double)] = []
        if fun.timed >= 3 {
            scores.append((kind: .early, score: Double(fun.before7) / known - 0.35))
            scores.append((kind: .night, score: Double(fun.night) / known - 0.35))
            scores.append((kind: .weekend, score: Double(fun.weekend) / known - 0.55))
        }
        scores.append((kind: .longHaul, score: Double(fun.long) / all - 0.4))
        if flights.count >= 4 { scores.append((kind: .hopper, score: Double(fun.short) / all - 0.6)) }
        if flights.count >= 5, let top = topAirline { scores.append((kind: .loyal, score: Double(top.count) / all - 0.75)) }
        scores.append((kind: .explorer, score: Double(fresh.count) / 6 - 0.34))
        if let best = scores.max(by: { $0.score < $1.score }), best.score > 0 { return best.kind }
        return flights.count >= 40 ? .frequent : flights.count >= 12 ? .regular : .easy
    }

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
        let fun = YearFun(flights: mine, year: year)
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
            case .compare: return fun.km >= 500
            case .air: return fun.minutes >= 120
            case .clock: return fun.forward + fun.back >= 3
            case .odd: return fun.earliest != nil || fun.gap != nil
            case .carbon: return fun.carbonKg >= 50
            case .persona: return stats.count >= 3
            }
        }
        return YearReviewData(year: year, flights: stats, planned: mine.filter { !$0.isPast }.count, fresh: fresh, stays: stays,
                              topAirline: airline, topAirport: airport, topRoute: route, topType: plane, fun: fun,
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
    private var fun: YearFun { data.fun }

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
        case .compare: String(localized: "Anders gesagt")
        case .air: String(localized: "Über den Wolken")
        case .clock: String(localized: "Zeitreise")
        case .odd: String(localized: "Kurios")
        case .carbon: String(localized: "Fussabdruck")
        case .persona: String(localized: "Dein Reisetyp")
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
        case .compare: compareCard
        case .air: airCard
        case .clock: clockCard
        case .odd: oddCard
        case .carbon: carbonCard
        case .persona: personaCard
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

    /// The line a card ends on.
    private func punch(_ text: String) -> some View {
        Text(verbatim: text).font(Board.mono(15, .semibold)).foregroundStyle(Board.fg).lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 22)
            .modifier(ReviewReveal(step: 3, live: live))
    }

    private func decimal(_ value: Double, _ digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }
    private func whole(_ value: Double) -> String { Int(value.rounded()).formatted() }
    /// A number of days, in years once it is more than one.
    private func span(_ days: Double) -> String {
        days >= 365 ? String(localized: "\(decimal(days / 365)) Jahre") : self.days(max(Int(days.rounded()), 1))
    }
    private func signed(_ hours: Int) -> String { (hours > 0 ? "+" : hours < 0 ? "−" : "") + "\(abs(hours)) h" }
    private func flightLine(_ f: Flight) -> String { "\(f.number) · \(route(f))" }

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
                row(String(localized: "In der Luft"), Fmt.countdown(Double(stats.minutes) * 60))
                if measured > 0 { row(String(localized: "Im Schnitt pro Flug"), Fmt.km(km / Double(measured))) }
                row(String(localized: "Pro Tag des Jahres"), Fmt.km(km / 365))
                if fun.long > 0 { row(String(localized: "Flüge über 4000 km"), String(fun.long)) }
            }
        }
    }

    // MARK: The cards that say it another way

    private var compareCard: some View {
        let km = fun.km
        let around = km / 40_075
        let station = max(Int((km / 27_600 * 60).rounded()), 1)
        let big = around >= 1 ? decimal(around) + " ×" : "\(Int((around * 100).rounded())) %"
        let under = around >= 1 ? String(localized: "um die Erde") : String(localized: "einer Runde um die Erde")
        let lines = [
            around >= 1 ? String(localized: "Die Erde ist rund. Du hast es nachgeprüft.")
                : String(localized: "Für die ganze Runde fehlt noch ein Stück. Nächstes Jahr."),
            String(localized: "Und das alles im Sitzen."),
            String(localized: "Luftlinie, versteht sich. Die Umwege gab es gratis dazu.")
        ]
        return VStack(alignment: .leading, spacing: 0) {
            hero(big)
            caption(under)
            rows {
                row(String(localized: "Zu Fuss"), span(km / 40), String(localized: "Bei acht Stunden Marsch am Tag"))
                row(String(localized: "Mit dem Velo"), span(km / 120), String(localized: "Bei 120 km am Tag, ohne Ruhetag"))
                row(String(localized: "Die Raumstation"), Fmt.duration(station), String(localized: "Länger braucht sie für deine Strecke nicht"))
                if km >= 38_440 {
                    row(String(localized: "Weg zum Mond"), "\(Int((km / 384_400 * 100).rounded())) %")
                } else {
                    row(String(localized: "Marathons"), whole(km / 42.195))
                }
            }
            punch(fun.pick(lines))
        }
    }

    private var airCard: some View {
        let m = Double(fun.minutes)
        let hours = String(Int((m / 60).rounded()))
        let share = m / 525_600 * 100
        let lines = [
            String(localized: "Tomatensaft schmeckt nur dort oben."),
            String(localized: "\(hours) Stunden Flugmodus. Niemand konnte dich erreichen."),
            String(localized: "Bei der Landung klatscht heute fast niemand mehr. Schade eigentlich.")
        ]
        return VStack(alignment: .leading, spacing: 0) {
            hero(Fmt.countdown(m * 60))
            caption(String(localized: "in der Luft"))
            rows {
                row(String(localized: "Fussballspiele"), whole(m / 90), String(localized: "Ohne Nachspielzeit"))
                row(String(localized: "Spielfilme"), whole(m / 110), String(localized: "Mit Abspann"))
                row(String(localized: "Nächte Schlaf"), decimal(m / 480), String(localized: "Acht Stunden am Stück – auf dem Papier"))
                row(String(localized: "Anteil des Jahres"), decimal(share, share < 1 ? 2 : 1) + " %")
            }
            punch(fun.pick(lines, 1))
        }
    }

    private var clockCard: some View {
        let net = fun.forward - fun.back
        let verdict = net == 0 ? String(localized: "Alles brav zurückgegeben.")
            : net > 0 ? String(localized: "Diese Stunden schuldet dir das Jahr noch.") : String(localized: "Geschenkte Stunden. Behalte sie.")
        let lines = [
            String(localized: "Dein Körper hat bei keiner davon mitgemacht."),
            String(localized: "Die innere Uhr führt darüber Buch."),
            String(localized: "Jetlag ist Fernweh mit Verspätung.")
        ]
        return VStack(alignment: .leading, spacing: 0) {
            hero("\(fun.forward + fun.back) h")
            caption(String(localized: "an der Uhr gedreht"))
            rows {
                row(String(localized: "Vorgestellt"), signed(fun.forward))
                row(String(localized: "Zurückgestellt"), signed(-fun.back))
                if let j = fun.jump { row(String(localized: "Grösster Sprung"), signed(j.hours), flightLine(j.flight)) }
                row(String(localized: "Unter dem Strich"), signed(net), verdict)
            }
            punch(fun.pick(lines, 2))
        }
    }

    private var oddCard: some View {
        let early = fun.earliest, late = fun.latest, gap = fun.gap
        let pause = gap.map { "\(Fmt.day($0.from)) – \(Fmt.day($0.to))" }
        return VStack(alignment: .leading, spacing: 0) {
            if let early {
                hero(Fmt.time(early.at, early.flight.departure.tz))
                caption(String(localized: "Frühester Abflug") + " · " + flightLine(early.flight))
            } else if let gap {
                hero(days(gap.days))
                caption(String(localized: "Längste Pause am Boden"))
            }
            rows {
                if let late { row(String(localized: "Spätester Abflug"), Fmt.time(late.at, late.flight.departure.tz), flightLine(late.flight)) }
                if early != nil, let gap { row(String(localized: "Längste Pause am Boden"), days(gap.days), pause) }
                if fun.before7 > 0 { row(String(localized: "Vor 7 Uhr abgeflogen"), times(fun.before7), String(localized: "Der Wecker weiss Bescheid")) }
                if fun.night > 0 { row(String(localized: "Nachtflüge"), times(fun.night)) }
                if fun.weekend > 0 { row(String(localized: "Am Wochenende"), times(fun.weekend)) }
                if fun.unlucky > 0 { row(String(localized: "Freitag, der 13."), times(fun.unlucky), String(localized: "Und trotzdem gelandet")) }
            }
        }
    }

    private var carbonCard: some View {
        let kg = fun.carbonKg
        let big = kg >= 1000 ? decimal(kg / 1000) + " t" : whole(kg) + " kg"
        return VStack(alignment: .leading, spacing: 0) {
            hero(big)
            caption(String(localized: "CO₂, grob geschätzt"))
            rows {
                row(String(localized: "Bäume"), whole(kg / 22), String(localized: "So viele brauchen ein Jahr, um das wieder zu binden"))
                row(String(localized: "Mit dem Auto"), Fmt.km(kg / 0.17), String(localized: "So weit käme ein Benziner mit gleich viel CO₂"))
                row(String(localized: "Cheeseburger"), whole(kg / 3), String(localized: "Als Vergleich, nicht als Menüvorschlag"))
                small(String(localized: "Grobe Schätzung: nur CO₂, ein Platz in der Economy. Was Flüge in der Höhe sonst noch bewirken, ist nicht mitgezählt."))
                    .padding(.top, 12)
            }
        }
    }

    private var personaCard: some View {
        let count = stats.count, timed = fun.timed
        let mostly = data.topAirline?.count ?? 0, airline = data.topAirline?.name ?? ""
        let name: String, why: String, line: String
        switch data.persona {
        case .early:
            name = String(localized: "Frühaufsteher")
            why = String(localized: "\(fun.before7) von \(timed) Abflügen vor 7 Uhr")
            line = String(localized: "Während andere noch schlafen, stehst du schon am Gate.")
        case .night:
            name = String(localized: "Nachteule")
            why = String(localized: "\(fun.night) von \(timed) Abflügen in der Nacht")
            line = String(localized: "Wenn der Flughafen leer wird, fängt deine Reise an.")
        case .weekend:
            name = String(localized: "Wochenend-Flieger")
            why = String(localized: "\(fun.weekend) von \(timed) Abflügen am Wochenende")
            line = String(localized: "Freitag Feierabend, Samstag woanders.")
        case .longHaul:
            name = String(localized: "Langstrecken-Profi")
            why = String(localized: "\(fun.long) von \(count) Flügen über 4000 km")
            line = String(localized: "Unter zwei Filmen und einer Mahlzeit steigst du gar nicht erst ein.")
        case .hopper:
            name = String(localized: "Kurzstrecken-Hüpfer")
            why = String(localized: "\(fun.short) von \(count) Flügen unter 800 km")
            line = String(localized: "Kaum oben, schon wieder unten. Für den Tomatensaft reicht es knapp.")
        case .loyal:
            name = String(localized: "Treue Seele")
            why = String(localized: "\(mostly) von \(count) Flügen mit \(airline)")
            line = String(localized: "Die Crew kennt bald deinen Namen.")
        case .explorer:
            name = String(localized: "Entdecker")
            why = String(localized: "\(data.fresh.count) neue Länder in einem Jahr")
            line = String(localized: "Dein Pass hatte ein gutes Jahr.")
        case .frequent:
            name = String(localized: "Vielflieger")
            why = String(localized: "\(count) Flüge in einem Jahr")
            line = String(localized: "Die Sicherheitskontrolle schaffst du mit geschlossenen Augen.")
        case .regular:
            name = String(localized: "Stammgast am Gate")
            why = String(localized: "\(count) Flüge in einem Jahr")
            line = String(localized: "Den Weg zum Gate findest du auch ohne Schilder.")
        case .easy:
            name = String(localized: "Geniesser")
            why = String(localized: "\(count) Flüge in einem Jahr")
            line = String(localized: "Wenige Flüge, dafür die richtigen.")
        }
        return VStack(alignment: .leading, spacing: 0) {
            hero(name)
            caption(why)
            Text(verbatim: line)
                .font(Board.mono(19, .semibold)).foregroundStyle(Board.fg).lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 30)
                .modifier(ReviewReveal(step: 2, live: live))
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
