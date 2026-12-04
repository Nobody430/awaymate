import SwiftUI
import MapKit
import AppIntents

/// What does not add up in a trip: nights without a stay, overlapping stays, another airport, passport.
struct TripHintsSection: View {
    let tripID: UUID
    let issues: [TripCheck.Issue]
    /// Hints the traveller ticked off as read, per trip ("trip:hint"); kept on this phone
    @AppStorage("hintsDone") private var doneRaw = ""
    @State private var showDone = false

    private var done: Set<String> {
        Set(doneRaw.split(separator: "\n").map { line -> String in
            // a tick from before the night hint was named by its end alone ("night-START-END") still counts
            guard let mark = line.range(of: ":night-"), let cut = line[mark.upperBound...].lastIndex(of: "-") else { return String(line) }
            return String(line[..<mark.upperBound]) + String(line[line.index(after: cut)...])
        })
    }
    private func key(_ issue: TripCheck.Issue) -> String { "\(tripID.uuidString):\(issue.id)" }

    /// A night hint is stored with the first night of its gap ("…@<day>"): the tick counts while the gap has not
    /// grown at the front. Time passing only moves the first night later, so a ticked hint does not come back by
    /// itself – a stay that falls away in front of the gap brings it back.
    private func isDone(_ issue: TripCheck.Issue, in ticks: Set<String>) -> Bool {
        let k = key(issue)
        if ticks.contains(k) { return true }
        guard let since = issue.since else { return false }
        return ticks.contains { line in
            guard line.hasPrefix(k + "@"), let stored = Int(line.dropFirst(k.count + 1)) else { return false }
            return since >= stored
        }
    }

    private func toggle(_ issue: TripCheck.Issue) {
        var d = done
        let k = key(issue)
        let was = isDone(issue, in: d)
        // whatever was stored for this hint goes, also an outdated tick for a gap that has grown since
        d = d.filter { $0 != k && !$0.hasPrefix(k + "@") }
        if !was { d.insert(issue.since.map { "\(k)@\($0)" } ?? k) }
        // what was ticked off for trips that no longer exist is dropped, so the list does not grow for ever
        let trips = Set(TripStore.shared.trips.map { $0.id.uuidString })
        d = d.filter { trips.contains(String($0.prefix(36))) }
        withAnimation { doneRaw = d.sorted().joined(separator: "\n") }
    }

    var body: some View {
        let ticks = done
        let open = issues.filter { !isDone($0, in: ticks) }
        let read = issues.filter { isDone($0, in: ticks) }
        if !issues.isEmpty {
            Section {
                ForEach(open) { row($0, isRead: false) }
                if showDone { ForEach(read) { row($0, isRead: true) } }
                if !read.isEmpty {
                    Button { withAnimation { showDone.toggle() } } label: {
                        Label(showDone ? String(localized: "Gelesene ausblenden") : String(localized: "Gelesene einblenden (\(read.count))"),
                              systemImage: showDone ? "eye.slash" : "eye")
                            .font(.subheadline)
                    }
                }
            } header: {
                Text("Hinweise")
            } footer: {
                if !open.isEmpty { Text("Gelesen? Haken setzen, dann verschwindet der Hinweis.") }
            }
        }
    }

    private func row(_ issue: TripCheck.Issue, isRead: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: issue.icon)
                .foregroundStyle(isRead ? Color.secondary : (issue.serious ? Color.red : Color.orange))
            Text(issue.text).font(.subheadline).foregroundStyle(isRead ? .secondary : .primary)
            Spacer(minLength: 8)
            Button { toggle(issue) } label: {
                Image(systemName: isRead ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(isRead ? Theme.accent : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text(isRead ? "Wieder anzeigen" : "Gelesen"))
        }
    }
}

/// Name and address of a stay in large letters, to hold up to a driver. Works without a connection.
struct AddressCardView: View {
    let booking: TravelBooking
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private var address: String {
        [booking.address, booking.address.localizedCaseInsensitiveContains(booking.city) ? "" : booking.city]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                Text(booking.name)
                    .font(.system(size: 44, weight: .bold))
                    .minimumScaleFactor(0.4)
                Text(address.isEmpty ? String(localized: "Keine Adresse eingetragen.") : address)
                    .font(.system(size: 34, weight: .medium))
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(address.isEmpty ? .secondary : .primary)
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = ([booking.name] + (address.isEmpty ? [] : [address])).joined(separator: "\n")
                    copied = true
                } label: {
                    Label(copied ? String(localized: "Kopiert") : String(localized: "Adresse kopieren"),
                          systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

/// Emergency number, plugs, currency, time difference and tipping for the countries of a trip.
struct CountryInfoView: View {
    struct Country: Identifiable {
        let code: String
        let tz: TimeZone
        var id: String { code }
    }

    let countries: [Country]
    let homeTZ: TimeZone
    @State private var rates: [String: Double] = FXCache.rates

    /// The countries the flights of a trip land in, without the one the trip starts from.
    static func countries(of flights: [Flight]) -> [Country] {
        let home = flights.first?.departure.countryCode
        var seen: Set<String> = []
        return flights.compactMap { f in
            guard let c = f.arrival.countryCode?.uppercased(), c != home?.uppercased(), CountryInfo.info(c) != nil,
                  seen.insert(c).inserted else { return nil }
            return Country(code: c, tz: f.arrival.tz)
        }
    }

    var body: some View {
        List {
            ForEach(countries) { c in
                Section(CountryInfo.name(c.code)) {
                    if let n = CountryInfo.emergencyText(c.code) { row("Notruf", n, "cross.case") }
                    if let info = CountryInfo.info(c.code) {
                        row("Steckdose", String(localized: "Typ \(info.plugs) · \(info.voltage) V"), "powerplug")
                        if info.currency != FX.home {
                            row("Währung", rates[info.currency].map {
                                "1 \(FX.home) = \($0.formatted(.number.precision(.significantDigits(3...5)))) \(info.currency)"
                            } ?? info.currency, "banknote")
                        }
                    }
                    row("Zeitverschiebung", offset(c.tz), "globe")
                    if let tip = CountryInfo.tip(c.code) { row("Trinkgeld", tip.label, "hand.thumbsup") }
                }
            }
            Section {} footer: {
                Text("Richtwerte ohne Gewähr. Der Wechselkurs wird bei Verbindung aktualisiert, alles andere ist auch offline da.")
            }
        }
        .navigationTitle("Landesinfo")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for currency in Set(countries.compactMap { CountryInfo.info($0.code)?.currency }) where currency != FX.home {
                if let r = try? await FX.perHome(currency) { rates[currency] = r }
            }
            FXCache.rates = rates
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String, _ icon: String) -> some View {
        LabeledContent {
            Text(value).multilineTextAlignment(.trailing)
        } label: {
            Label(title, systemImage: icon)
        }
    }

    private func offset(_ tz: TimeZone) -> String {
        let diff = (tz.secondsFromGMT() - homeTZ.secondsFromGMT()) / 60
        if diff == 0 { return String(localized: "keine") }
        let h = Double(abs(diff)) / 60
        return (diff > 0 ? "+" : "−") + h.formatted(.number.precision(.fractionLength(0...1))) + " h"
    }
}

/// Last known exchange rates, so the country page also shows them without a connection.
enum FXCache {
    /// Kept per own currency: after a change of the own currency the old rates are not shown as if they were new.
    static var rates: [String: Double] {
        get {
            guard UserDefaults.standard.string(forKey: "fxRatesBase") == FX.home else { return [:] }
            return UserDefaults.standard.dictionary(forKey: "fxRates") as? [String: Double] ?? [:]
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "fxRates")
            UserDefaults.standard.set(FX.home, forKey: "fxRatesBase")
        }
    }
}

/// How to get into the stay, in large letters: door code, key box, the host's note.
struct AccessCardView: View {
    let bookings: [TravelBooking]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(bookings) { b in
                        VStack(alignment: .leading, spacing: 10) {
                            Label(b.name, systemImage: "key.fill").font(.headline).foregroundStyle(.secondary)
                            // opened on purpose, so ask for Face ID right away
                            LockedCode(code: b.access ?? "", askAtOnce: true)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Zugang")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("deviceDidShake")
    static let showNow = Notification.Name("showNow")
}

/// "Jetzt anzeigen" for the Shortcuts app: put it on the Action Button or on a double tap on the back of the
/// phone, and the card opens from anywhere – iOS lets no app notice a shake while it is not on screen.
struct ShowNowIntent: AppIntent {
    static var title: LocalizedStringResource = "Jetzt anzeigen"
    static var description = IntentDescription("Zeigt, was gerade ansteht: Flug, Unterkunft und Zugang.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        NowCard.pending = true
        NotificationCenter.default.post(name: .showNow, object: nil)
        return .result()
    }
}

extension UIWindow {
    /// SwiftUI has no shake gesture of its own: the window passes it on.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { NotificationCenter.default.post(name: .deviceDidShake, object: nil) }
        super.motionEnded(motion, with: event)
    }
}

/// What matters right now, shown when the phone is shaken: the flight that is on, and the stay to get to or into.
@MainActor
struct NowCard {
    enum Phase { case before, air, landed }
    var flight: Flight?
    var phase: Phase = .before
    var stays: [TravelBooking] = []
    /// What the plan has for today and is not done yet, with a place found on the map
    var places: [TripPlan.Item] = []
    /// The trip each of today's places belongs to (same order as `places`), so one can be ticked off from the card.
    var placeTrips: [UUID] = []

    /// Set when the card was asked for from outside the app (shortcut, link) before the app was on screen.
    static var pending = false

    /// nil when nothing is on: no flight within a day, none just landed, no stay today.
    static func current() -> NowCard? {
        let now = Date()
        let flights = FlightStore.shared.flights.filter { $0.normalizedStatus != .canceled }
        var card = NowCard()
        if let f = flights.first(where: { $0.isInAir }) {
            card.flight = f
            card.phase = .air
        } else if let f = flights.filter({ f in
            guard let arr = f.arrival.best else { return false }
            return arr <= now && arr > now.addingTimeInterval(-4 * 3600) && (f.normalizedStatus == .arrived || f.departure.runway != nil || f.isPast)
        }).max(by: { ($0.arrival.best ?? .distantPast) < ($1.arrival.best ?? .distantPast) }) {
            card.flight = f
            card.phase = .landed
        } else if let f = flights.filter({ f in
            guard let dep = f.departure.best, !f.normalizedStatus.isFinal else { return false }
            return dep > now.addingTimeInterval(-3600) && dep < now.addingTimeInterval(24 * 3600)
        }).min(by: { ($0.departure.best ?? .distantFuture) < ($1.departure.best ?? .distantFuture) }) {
            card.flight = f
            card.phase = .before
        }
        // just landed: the stay to go to; otherwise the stay of today
        if card.phase == .landed, let f = card.flight, let h = HotelRoute.hotel(after: f, flights: FlightStore.shared.flights) {
            card.stays = [h]
        } else if card.phase != .air {
            card.stays = BookingStore.shared.staysNow
        }
        if card.phase != .air {
            let key = TripPlan.dayKey()
            let today = TripStore.shared.trips.flatMap { trip in
                (trip.plan?.days ?? []).filter { $0.date == key }.flatMap(\.items).map { (trip.id, $0) }
            }.filter { !$0.1.isDone && $0.1.coordinate != nil }
            card.places = today.map(\.1)
            card.placeTrips = today.map(\.0)
        }
        return card.flight == nil && card.stays.isEmpty && card.places.isEmpty ? nil : card
    }
}

struct NowCardView: View {
    let card: NowCard
    @Environment(\.dismiss) private var dismiss
    /// Places ticked off on this card (they stay visible, struck through, so a tap by mistake can be undone)
    @State private var ticked: Set<Int> = []

    /// Ticks today's item off (or on again) in its trip's plan – the same as the tick in the trip plan.
    private func tick(_ index: Int) {
        guard index < card.places.count, index < card.placeTrips.count,
              var trip = TripStore.shared.trips.first(where: { $0.id == card.placeTrips[index] }),
              var plan = trip.plan else { return }
        let item = card.places[index]
        let key = TripPlan.dayKey()
        // in whichever of today's entries the item stands (a day can be written as more than one)
        var hit: (day: Int, item: Int)?
        for d in plan.days.indices where plan.days[d].date == key && hit == nil {
            if let i = plan.days[d].items.firstIndex(where: { $0.title == item.title && $0.time == item.time }) { hit = (d, i) }
        }
        guard let hit else { return }
        let done = !ticked.contains(index)
        plan.days[hit.day].items[hit.item].done = done ? true : nil
        trip.plan = plan
        TripStore.shared.upsert(trip)
        if done { ticked.insert(index) } else { ticked.remove(index) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let f = card.flight { flight(f) }
                    ForEach(card.stays) { stay($0) }
                    if !card.places.isEmpty { places }
                    if card.flight == nil, card.stays.isEmpty, card.places.isEmpty {
                        Text("Gerade steht nichts an.").font(.title3).foregroundStyle(.secondary)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Jetzt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }

    @ViewBuilder private func flight(_ f: Flight) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(f.number) · \(f.departure.code) → \(f.arrival.code)", systemImage: "airplane")
                .font(.headline).foregroundStyle(.secondary)
            switch card.phase {
            case .before:
                big(String(localized: "Abflug \(Fmt.time(f.departure.best, f.departure.tz))"))
                if let g = f.departure.gate, !g.isEmpty { big(String(localized: "Gate \(g)")) }
                if let t = f.departure.terminal, !t.isEmpty { small(String(localized: "Terminal \(t)")) }
                small(f.normalizedStatus.label)
            case .air:
                big(String(localized: "Landung \(Fmt.time(f.arrival.best, f.arrival.tz))"))
                if let b = f.arrival.baggageBelt, !b.isEmpty { small(String(localized: "Gepäckband \(b)")) }
            case .landed:
                if let b = f.arrival.baggageBelt, !b.isEmpty { big(String(localized: "Gepäckband \(b)")) }
                small(String(localized: "Gelandet \(Fmt.time(f.arrival.best, f.arrival.tz))"))
            }
        }
    }

    @ViewBuilder private func stay(_ b: TravelBooking) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(b.name, systemImage: "bed.double").font(.headline).foregroundStyle(.secondary)
            if let access = b.access, !access.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label("Zugang", systemImage: "key.fill").font(.subheadline).foregroundStyle(.secondary)
                LockedCode(code: access)
            }
            if !b.address.isEmpty {
                Text(b.address).font(.title3)
                RideMenu(uber: { Task { await Ride.uber(to: b) } }, address: HotelRoute.streetAddress(b)) {
                    Label("Taxi von meinem Standort", systemImage: "car.side.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            Button { Task { _ = await Ride.to(b, Ride.route) } } label: {
                Label("Route von meinem Standort", systemImage: "location").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            if b.hasPlace {
                Button { Maps.look([b.name, b.address.isEmpty ? b.city : b.address]) } label: {
                    Label("In Google Maps ansehen", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    /// Today's places from the trip plan, each with a ride there from where you are.
    private var places: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Heute geplant", systemImage: "map").font(.headline).foregroundStyle(.secondary)
            ForEach(Array(card.places.prefix(4).enumerated()), id: \.offset) { index, item in
                let isTicked = ticked.contains(index)
                HStack(spacing: 10) {
                    Button { tick(index) } label: {
                        Image(systemName: isTicked ? "checkmark.circle.fill" : "circle").font(.title2)
                            .foregroundStyle(isTicked ? Theme.accent : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(isTicked ? "Wieder offen" : "Erledigt"))
                    // the name opens Google Maps on the place: photos, hours, what it is at all
                    Button { Maps.look([item.title, item.found ?? item.address]) } label: {
                        Label(item.title, systemImage: "photo.on.rectangle").font(.title3.weight(.semibold)).lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .strikethrough(isTicked).foregroundStyle(isTicked ? .secondary : .primary)
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 8)
                    if let c = item.coordinate, !isTicked {
                        RideMenu(uber: {
                            let place = MKMapItem(placemark: MKPlacemark(coordinate: c))
                            place.name = item.title
                            Ride.uber(to: place, address: item.found ?? item.title)
                        }, address: item.found ?? item.address ?? item.title) {
                            Label("Taxi", systemImage: "car.side.fill")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }

    private func big(_ text: String) -> some View { Text(text).font(.system(size: 40, weight: .bold)).minimumScaleFactor(0.5) }
    private func small(_ text: String) -> some View { Text(text).font(.title3).foregroundStyle(.secondary) }
}
