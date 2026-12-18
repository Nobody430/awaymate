import SwiftUI
import MapKit

/// Finds the places of a plan on the map. An assistant only names a place; where it is comes from the map alone,
/// and a place the map does not know gets no ride button.
@MainActor
enum PlanPlaces {
    /// The stays of a trip that could be found on the map, each looked up once.
    /// (by the stay as it is written: a corrected address is looked up afresh)
    private static var stayCache: [String: CLLocationCoordinate2D] = [:]

    private static func stays(of trip: Trip) -> [TravelBooking] {
        BookingStore.shared.bookings(for: trip).filter { $0.kind == .hotel && !$0.cancelled }
    }

    private static func coordinate(_ stay: TravelBooking) async -> CLLocationCoordinate2D? {
        if let lat = stay.lat, let lon = stay.lon, abs(lat) <= 90, abs(lon) <= 180 { return CLLocationCoordinate2D(latitude: lat, longitude: lon) }
        let key = [stay.id.uuidString, stay.address, stay.city, stay.name].joined(separator: "|")
        if let known = stayCache[key] { return known }
        let found = await HotelRoute.locate(stay, near: nil)?.placemark.coordinate
        if let found { stayCache[key] = found }
        return found
    }

    /// Where to look: at the stay of that day (close by), otherwise around the stay nearest in time (the same part
    /// of the world, but the traveller may be a thousand kilometres on).
    static func anchor(for day: String, trip: Trip) async -> (centre: CLLocationCoordinate2D, exact: Bool)? {
        let all = stays(of: trip)
        if let stay = all.first(where: { TripPlan.dayKey($0.startDay) <= day && day <= TripPlan.dayKey($0.endDay) }),
           let c = await coordinate(stay) { return (c, true) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        let date = f.date(from: day) ?? Date()
        let nearest = all.min { abs($0.startDay.timeIntervalSince(date)) < abs($1.startDay.timeIntervalSince(date)) }
        guard let nearest, let c = await coordinate(nearest) else { return nil }
        return (c, false)
    }

    enum Outcome {
        case hits([MKMapItem])
        /// The map could not be asked right now (no connection, too many questions at once): try again later.
        case failed
    }

    static func search(_ text: String, near: (centre: CLLocationCoordinate2D, exact: Bool)?) async -> Outcome {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let near {
            let span: CLLocationDistance = near.exact ? 80_000 : 2_500_000
            request.region = MKCoordinateRegion(center: near.centre, latitudinalMeters: span, longitudinalMeters: span)
        }
        do {
            let items = try await MKLocalSearch(request: request).start().mapItems
            guard let near else { return .hits(items) }
            // the region is only a hint to the map; what lies on another continent is another place of the same name
            return .hits(items.filter { Geo.distanceKm($0.placemark.coordinate, near.centre) < (near.exact ? 400 : 4000) })
        } catch let error as MKError where error.code == .placemarkNotFound {
            return .hits([])
        } catch {
            return .failed
        }
    }

    static func line(_ item: MKMapItem) -> String {
        [item.name, item.placemark.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Looks up the next few items that name a place and have none yet. Returns the plan with what was found, or
    /// nil if nothing changed. A few at a time, with a pause: asked too fast, the map stops answering.
    static func locate(_ plan: TripPlan, trip: Trip) async -> TripPlan? {
        var out = plan
        var changed = false
        var asked = 0
        for d in out.days.indices {
            // a to-do or a reminder is no place: what an earlier version found for it by chance is dropped
            for i in out.days[d].items.indices where !out.days[d].items[i].isPlace && out.days[d].items[i].picked != true
                && (out.days[d].items[i].lat != nil || out.days[d].items[i].missing == true) {
                out.days[d].items[i].lat = nil
                out.days[d].items[i].lon = nil
                out.days[d].items[i].found = nil
                out.days[d].items[i].missing = nil
                changed = true
            }
            var near: (centre: CLLocationCoordinate2D, exact: Bool)?
            var anchored = false
            for i in out.days[d].items.indices where out.days[d].items[i].isPlace && out.days[d].items[i].lat == nil
                && out.days[d].items[i].missing != true {
                guard asked < 8 else { return changed ? out : nil }
                guard !Task.isCancelled else { return changed ? out : nil }
                if !anchored { near = await anchor(for: out.days[d].date, trip: trip); anchored = true }
                let item = out.days[d].items[i]
                let query = [item.title, item.address ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
                if asked > 0 { try? await Task.sleep(for: .milliseconds(700)) }
                if Task.isCancelled { return changed ? out : nil }
                asked += 1
                switch await search(query, near: near) {
                case .failed:
                    DiagLog.add("plan", "Ortssuche zurzeit nicht möglich – wird später wiederholt")
                    return changed ? out : nil
                case .hits(let hits):
                    if let hit = hits.first {
                        out.days[d].items[i].lat = hit.placemark.coordinate.latitude
                        out.days[d].items[i].lon = hit.placemark.coordinate.longitude
                        out.days[d].items[i].found = line(hit)
                    } else {
                        out.days[d].items[i].missing = true
                    }
                    changed = true
                }
            }
        }
        return changed ? out : nil
    }
}

/// A sync can replace a plan while a swipe action, picker or the Now card is open.
/// A title and time alone cannot distinguish two stops on the same day.
struct PlanSpot: Identifiable, Hashable {
    let day: Int
    let item: Int
    let date: String
    let value: TripPlan.Item
    var id: String { "\(day)-\(item)" }

    init(plan: TripPlan, day: Int, item: Int) {
        self.day = day
        self.item = item
        date = plan.days[day].date
        value = plan.days[day].items[item]
    }

    func matches(_ plan: TripPlan, ticked: Bool = false) -> Bool {
        guard plan.days.indices.contains(day), plan.days[day].date == date,
              plan.days[day].items.indices.contains(item) else { return false }
        var expected = value
        if ticked { expected.done = true }
        return plan.days[day].items[item] == expected
    }
}

/// The day-by-day plan of a trip. An assistant writes it; here it is used: what is on today on top, with the distance
/// from where you are and a ride or route there, ticked off when done, and moved between days as the trip goes.
struct TripPlanView: View {
    @State private var store = TripStore.shared
    @State private var confirmRemove = false
    @State private var here: CLLocation?
    @State private var locator = OneShotLocation()
    @State private var adding = false
    @State private var addingTask = false
    @State private var taskText = ""
    @State private var fixing: PlanSpot?
    @State private var moving: PlanSpot?
    let tripID: UUID

    private var today: String { TripPlan.dayKey() }

    private func save(_ plan: TripPlan, touch: Bool = true) {
        guard var trip = store.trips.first(where: { $0.id == tripID }) else { return }
        trip.plan = plan
        store.upsert(trip, touch: touch)
    }

    private func change(_ spot: PlanSpot? = nil, _ edit: (inout TripPlan) -> Void) {
        guard let trip = store.trips.first(where: { $0.id == tripID }) else { return }
        var plan = trip.plan ?? .empty
        if let spot, !spot.matches(plan) { return }
        edit(&plan)
        save(plan)
    }

    var body: some View {
        if let trip = store.trips.first(where: { $0.id == tripID }) {
            let plan = trip.plan ?? .empty
            List {
                if !plan.summary.isEmpty { Section { Text(plan.summary) } }
                todaySection(plan)
                ForEach(Array(plan.days.enumerated()), id: \.offset) { index, day in
                    if day.date != today {
                        Section {
                            ForEach(Array(day.items.enumerated()), id: \.offset) { i, item in
                                row(item, PlanSpot(plan: plan, day: index, item: i), isToday: false)
                            }
                        } header: {
                            Text(day.title.isEmpty ? dayLabel(day.date) : "\(dayLabel(day.date)) · \(day.title)")
                        }
                    }
                }
                if !plan.tips.isEmpty {
                    Section("Tipps") {
                        ForEach(Array(plan.tips.enumerated()), id: \.offset) { _, tip in Label(tip, systemImage: "lightbulb").font(.subheadline) }
                    }
                }
                if !plan.budget.isEmpty { Section("Budget") { Text(plan.budget) } }
                if trip.plan != nil {
                    Section {
                        Button("Plan entfernen", role: .destructive) { confirmRemove = true }
                    } footer: {
                        Text("Ein Vorschlag deines Assistenten – Öffnungszeiten, Preise und Sicherheitslage vor Ort prüfen. Schau vor dem Bestellen auf das Ziel, das die Fahr-App anzeigt.")
                    }
                }
            }
            .navigationTitle("Reiseplan")
            .confirmationDialog("Reiseplan entfernen?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Entfernen", role: .destructive) {
                    guard var t = store.trips.first(where: { $0.id == tripID }), t.plan == plan else { return }
                    t.plan = nil
                    store.upsert(t)
                }
                Button("Abbrechen", role: .cancel) {}
            }
            .confirmationDialog("Auf welchen Tag?", isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
                if let spot = moving {
                    ForEach(targets(plan, trip, except: spot), id: \.self) { key in
                        Button(key == today ? String(localized: "Heute") : dayLabel(key)) {
                            change(spot) { $0.move(day: spot.day, item: spot.item, to: key) }
                        }
                    }
                }
            }
            .toolbar {
                if trip.plan != nil { ShareLink(item: shareText(trip.name, plan)) { Image(systemName: "square.and.arrow.up") } }
            }
            .alert("Aufgabe hinzufügen", isPresented: $addingTask) {
                TextField("Was ist zu tun?", text: $taskText)
                Button("Hinzufügen") {
                    let text = taskText.trimmingCharacters(in: .whitespacesAndNewlines)
                    taskText = ""
                    guard !text.isEmpty else { return }
                    change { plan in
                        let d = plan.day(today)
                        plan.days[d].items.append(TripPlan.Item(time: "", title: text, description: "", kind: "task"))
                    }
                }
                Button("Abbrechen", role: .cancel) { taskText = "" }
            }
            .sheet(isPresented: $adding) {
                PlaceSearchView(title: String(localized: "Ort hinzufügen"), query: "", trip: trip, day: today) { hit in
                    change { plan in
                        let d = plan.day(today)
                        plan.days[d].items.append(TripPlan.Item(time: "", title: hit.name ?? PlanPlaces.line(hit), description: "", kind: "sight",
                                                                 lat: hit.placemark.coordinate.latitude, lon: hit.placemark.coordinate.longitude,
                                                                 found: PlanPlaces.line(hit), picked: true))
                    }
                }
            }
            .sheet(item: $fixing) { spot in
                if spot.matches(plan) {
                    PlaceSearchView(title: String(localized: "Ort suchen"), query: spot.value.title, trip: trip,
                                    day: spot.date) { hit in
                        change(spot) { plan in
                            plan.days[spot.day].items[spot.item].lat = hit.placemark.coordinate.latitude
                            plan.days[spot.day].items[spot.item].lon = hit.placemark.coordinate.longitude
                            plan.days[spot.day].items[spot.item].found = PlanPlaces.line(hit)
                            plan.days[spot.day].items[spot.item].picked = true
                            plan.days[spot.day].items[spot.item].missing = nil
                        }
                    }
                }
            }
            // places are looked up by the app; this is its own doing and must not look newer than a plan the
            // assistant rewrote in the meantime
            .task(id: plan) {
                if let located = await PlanPlaces.locate(plan, trip: trip), store.trips.first(where: { $0.id == tripID })?.plan == plan {
                    save(located, touch: false)
                }
            }
            .task { if here == nil { here = await locator.current() } }
        }
    }

    /// The days an item can be moved to: today, tomorrow, and every day of the plan and of the trip from today on.
    private func targets(_ plan: TripPlan, _ trip: Trip, except spot: PlanSpot) -> [String] {
        var keys: Set<String> = [today, TripDay.key(TripDay.today + 1)]
        for d in plan.days where d.date >= today { keys.insert(d.date) }
        var day = max(trip.firstDay, TripDay.today)
        while day <= trip.lastDay, keys.count < 16 { keys.insert(TripDay.key(day)); day += 1 }
        let current = plan.days.indices.contains(spot.day) ? plan.days[spot.day].date : ""
        return keys.filter { $0 != current }.sorted()
    }

    private func distance(_ item: TripPlan.Item) -> Double? {
        guard let here, let c = item.coordinate else { return nil }
        return Geo.distanceKm(here.coordinate, c)
    }

    @ViewBuilder
    private func todaySection(_ plan: TripPlan) -> some View {
        // every entry that carries today's date: an assistant may have written the day as two ("morning", "evening"),
        // and the list below leaves out all of them
        let todays = plan.days.indices.filter { plan.days[$0].date == today }
        let spots: [PlanSpot] = todays.flatMap { d in plan.days[d].items.indices.map { PlanSpot(plan: plan, day: d, item: $0) } }
        // what is still open first, the nearest on top; what is done at the end
        let ordered = spots.sorted { a, b in
            let x = plan.days[a.day].items[a.item], y = plan.days[b.day].items[b.item]
            if x.isDone != y.isDone { return !x.isDone }
            return (distance(x) ?? .infinity) < (distance(y) ?? .infinity)
        }
        Section {
            if ordered.isEmpty {
                Text("Hol dir aus den Tagen unten, was du heute machen willst, oder füge einen Ort hinzu.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(ordered) { spot in row(plan.days[spot.day].items[spot.item], spot, isToday: true) }
            Button { adding = true } label: { Label("Ort hinzufügen", systemImage: "plus") }
            Button { addingTask = true } label: { Label("Aufgabe hinzufügen", systemImage: "checklist") }
        } header: {
            Text("Heute · \(dayLabel(today))")
        }
    }

    @ViewBuilder
    private func row(_ item: TripPlan.Item, _ spot: PlanSpot, isToday: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    change(spot) { $0.days[spot.day].items[spot.item].done = !item.isDone }
                } label: {
                    Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").font(.title3)
                        .foregroundStyle(item.isDone ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(item.isDone ? "Wieder offen" : "Erledigt"))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(item.title, systemImage: icon(item.kind)).font(.subheadline.weight(.semibold))
                            .strikethrough(item.isDone).foregroundStyle(item.isDone ? .secondary : .primary)
                        Spacer(minLength: 6)
                        if !item.time.isEmpty { Text(item.time).font(.caption).foregroundStyle(.secondary) }
                    }
                    if !item.description.isEmpty { Text(item.description).font(.caption).foregroundStyle(.secondary).lineLimit(isToday ? 4 : 2) }
                    if let found = item.found, item.lat != nil {
                        Text([distance(item).map { Fmt.km($0) }, found].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    } else if item.missing == true, !(item.address ?? "").isEmpty {
                        // only worth a warning when a place was named and the map did not know it
                        Button { fixing = spot } label: {
                            Label("Ort nicht gefunden – antippen zum Suchen", systemImage: "mappin.slash").font(.caption2)
                        }
                        .buttonStyle(.plain).foregroundStyle(.orange)
                    }
                }
            }
            if !item.isDone {
                // Words on the buttons while they fit on one line; with large text, only the symbols (each still says
                // what it does to VoiceOver) – never a word broken over two lines.
                ViewThatFits(in: .horizontal) {
                    actions(item, spot: spot, isToday: isToday, words: true)
                    actions(item, spot: spot, isToday: isToday, words: false)
                }
            }
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                change(spot) { plan in
                    plan.days[spot.day].items.remove(at: spot.item)
                    plan.days.removeAll { $0.items.isEmpty && $0.title.isEmpty }
                }
            } label: { Label("Löschen", systemImage: "trash") }
        }
        .swipeActions(edge: .leading) {
            Button { moving = spot } label: { Label("Verschieben", systemImage: "calendar") }.tint(Theme.accent)
            Button { fixing = spot } label: {
                Label(item.coordinate != nil ? String(localized: "Ort ändern") : String(localized: "Ort suchen"), systemImage: "mappin.and.ellipse")
            }
            .tint(.gray)
        }
    }

    @ViewBuilder
    private func actions(_ item: TripPlan.Item, spot: PlanSpot, isToday: Bool, words: Bool) -> some View {
        HStack(spacing: 8) {
            if let c = item.coordinate {
                RideMenu(uber: { Ride.uber(to: mapItem(item, c), address: item.found ?? item.title) },
                         address: item.found ?? item.address ?? item.title) {
                    button("Taxi", "car.side.fill", words)
                }
                .buttonStyle(.borderedProminent)
                Button { Maps.route(to: mapItem(item, c)) } label: { button("Route", "location.fill", words) }
            }
            if item.isPlace {
                // the same words the map found the place with, so Google shows the same place
                Button { Maps.look([item.title, item.found ?? item.address]) } label: { button("Ansehen", "photo.on.rectangle", words) }
            }
            Spacer(minLength: 0)
            if !isToday {
                Button { change(spot) { $0.move(day: spot.day, item: spot.item, to: today) } } label: {
                    button("Heute", "arrow.up.to.line", words)
                }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .buttonBorderShape(.capsule)
    }

    private func button(_ title: LocalizedStringKey, _ symbol: String, _ words: Bool) -> some View {
        Label(title, systemImage: symbol)
            .labelStyle(words ? AnyLabelStyle(.titleAndIcon) : AnyLabelStyle(.iconOnly))
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize()
    }

    private func mapItem(_ item: TripPlan.Item, _ c: CLLocationCoordinate2D) -> MKMapItem {
        let place = MKMapItem(placemark: MKPlacemark(coordinate: c))
        place.name = item.title
        return place
    }

    private func icon(_ kind: String) -> String {
        ["sight": "building.columns", "food": "fork.knife", "activity": "figure.hiking", "transport": "tram",
         "relax": "sun.max", "nightlife": "music.note", "shopping": "bag", "task": "checklist", "note": "note.text"][kind] ?? "mappin"
    }

    private func dayLabel(_ iso: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: iso) else { return iso }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private func shareText(_ name: String, _ plan: TripPlan) -> String {
        var s = "🗺️ \(name)\n\n\(plan.summary)\n"
        for d in plan.days {
            s += "\n\(dayLabel(d.date)) – \(d.title)\n"
            for i in d.items { s += "• \(i.time) \(i.title)\n" }
        }
        return s
    }
}

/// Search for a place by name; the traveller picks the right hit and so confirms where it is.
struct PlaceSearchView: View {
    let title: String
    @State var query: String
    let trip: Trip
    let day: String
    let pick: (MKMapItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var hits: [MKMapItem] = []
    @State private var searching = false
    @State private var searched = false
    @State private var failed = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Name oder Adresse", text: $query).submitLabel(.search).onSubmit { run() }
                    Button { run() } label: { Label("Suchen", systemImage: "magnifyingglass") }
                        .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                }
                Section {
                    if searching { HStack { ProgressView(); Text("Suche …").foregroundStyle(.secondary) } }
                    if failed, !searching { Text("Die Karte antwortet gerade nicht. Versuch es in einem Moment noch einmal.").foregroundStyle(.orange) }
                    if searched, hits.isEmpty, !searching, !failed { Text("Nichts gefunden. Versuch es mit der Adresse oder dem Namen in der Landessprache.").foregroundStyle(.secondary) }
                    ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in
                        Button {
                            pick(hit)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.name ?? "").foregroundStyle(.primary)
                                Text(hit.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    if !hits.isEmpty { Text("Wähle den richtigen Treffer. Dieser Ort geht als Ziel an Uber und an die Karte.") }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .task { if !query.isEmpty { run() } }
            .onChange(of: query) { _, _ in
                searchTask?.cancel()
                hits = []
                searching = false
                searched = false
                failed = false
            }
            .onDisappear { searchTask?.cancel() }
        }
    }

    private func run() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !searching else { return }
        searching = true
        hits = []
        searchTask = Task {
            let near = await PlanPlaces.anchor(for: day, trip: trip)
            guard !Task.isCancelled else { return }
            let outcome = await PlanPlaces.search(text, near: near)
            guard !Task.isCancelled else { return }
            switch outcome {
            case .hits(let found):
                hits = Array(found.prefix(12))
                failed = false
            case .failed:
                hits = []
                failed = true
            }
            searching = false
            searched = true
        }
    }
}

struct BookingRow: View {
    let booking: TravelBooking
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: booking.symbol).frame(width: 30, height: 30).background(Theme.card, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(booking.name).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }

    private var detail: String {
        var parts = [booking.city]
        if booking.kind == .hotel || booking.kind == .car {
            parts.append("\(booking.startDay.formatted(.dateTime.day().month(.abbreviated))) – \(booking.endDay.formatted(.dateTime.day().month(.abbreviated)))")
            if booking.kind == .hotel && booking.nights > 0 { parts.append(String(localized: "\(booking.nights) Nächte")) }
        } else {
            parts.append(booking.startDay.formatted(.dateTime.day().month(.abbreviated)))
        }
        if !booking.bookingReference.isEmpty { parts.append(String(localized: "Code \(booking.bookingReference)")) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Lets one view switch between two label styles.
struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView
    init<S: LabelStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
