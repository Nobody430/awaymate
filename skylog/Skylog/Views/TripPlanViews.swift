import SwiftUI
import MapKit

/// Finds the places of a plan on the map. An assistant only names a place; where it is comes from the map alone,
/// and a place the map does not know gets no ride button.
@MainActor
enum PlanPlaces {
    /// Where the traveller stays on that day, as the middle of the search and as a check on what is found.
    static func anchor(for day: String, trip: Trip) async -> CLLocationCoordinate2D? {
        let stays = BookingStore.shared.bookings(for: trip).filter { $0.kind == .hotel && !$0.cancelled }
        let stay = stays.first { TripPlan.dayKey($0.startDay) <= day && day <= TripPlan.dayKey($0.endDay) } ?? stays.first
        guard let stay else { return nil }
        return await HotelRoute.locate(stay, near: nil)?.placemark.coordinate
    }

    static func search(_ text: String, near: CLLocationCoordinate2D?) async -> [MKMapItem] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let near { request.region = MKCoordinateRegion(center: near, latitudinalMeters: 60_000, longitudinalMeters: 60_000) }
        let items = (try? await MKLocalSearch(request: request).start().mapItems) ?? []
        guard let near else { return items }
        return items.filter { Geo.distanceKm($0.placemark.coordinate, near) < 150 }      // another city of the same name is not it
    }

    static func line(_ item: MKMapItem) -> String {
        [item.name, item.placemark.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Looks up every item that has no place yet. Returns the plan with what was found, or nil if nothing changed.
    static func locate(_ plan: TripPlan, trip: Trip) async -> TripPlan? {
        var out = plan
        var changed = false
        var asked = 0
        for d in out.days.indices {
            var near: CLLocationCoordinate2D?
            var anchored = false
            // a to-do or a reminder is no place: what an earlier version found for it by chance is dropped
            for i in out.days[d].items.indices where !out.days[d].items[i].isPlace && out.days[d].items[i].picked != true
                && (out.days[d].items[i].lat != nil || out.days[d].items[i].searched == true) {
                out.days[d].items[i].lat = nil
                out.days[d].items[i].lon = nil
                out.days[d].items[i].found = nil
                out.days[d].items[i].searched = nil
                changed = true
            }
            for i in out.days[d].items.indices where out.days[d].items[i].isPlace && out.days[d].items[i].lat == nil
                && out.days[d].items[i].searched != true {
                guard asked < 25 else { return changed ? out : nil }
                if !anchored { near = await anchor(for: out.days[d].date, trip: trip); anchored = true }
                let item = out.days[d].items[i]
                let query = [item.title, item.address ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
                asked += 1
                if let hit = await search(query, near: near).first {
                    out.days[d].items[i].lat = hit.placemark.coordinate.latitude
                    out.days[d].items[i].lon = hit.placemark.coordinate.longitude
                    out.days[d].items[i].found = line(hit)
                } else {
                    out.days[d].items[i].searched = true
                }
                changed = true
            }
        }
        return changed ? out : nil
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
    @State private var fixing: Spot?
    @State private var moving: Spot?
    let tripID: UUID

    /// One item of the plan, by where it sits.
    struct Spot: Identifiable, Hashable {
        let day: Int
        let item: Int
        var id: String { "\(day)-\(item)" }
    }

    private var today: String { TripPlan.dayKey() }

    private func save(_ plan: TripPlan, touch: Bool = true) {
        guard var trip = store.trips.first(where: { $0.id == tripID }) else { return }
        trip.plan = plan
        store.upsert(trip, touch: touch)
    }

    private func change(_ edit: (inout TripPlan) -> Void) {
        guard let trip = store.trips.first(where: { $0.id == tripID }) else { return }
        var plan = trip.plan ?? .empty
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
                                row(item, Spot(day: index, item: i), isToday: false)
                            }
                        } header: {
                            Text(day.title.isEmpty ? dayLabel(day.date) : "\(dayLabel(day.date)) · \(day.title)")
                        }
                    }
                }
                if !plan.tips.isEmpty {
                    Section("Tipps") {
                        ForEach(plan.tips, id: \.self) { Label($0, systemImage: "lightbulb").font(.subheadline) }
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
                    var t = trip
                    t.plan = nil
                    store.upsert(t)
                }
                Button("Abbrechen", role: .cancel) {}
            }
            .confirmationDialog("Auf welchen Tag?", isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
                if let spot = moving {
                    ForEach(targets(plan, trip, except: spot), id: \.self) { key in
                        Button(key == today ? String(localized: "Heute") : dayLabel(key)) {
                            change { $0.move(day: spot.day, item: spot.item, to: key) }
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
                if plan.days.indices.contains(spot.day), plan.days[spot.day].items.indices.contains(spot.item) {
                    PlaceSearchView(title: String(localized: "Ort suchen"), query: plan.days[spot.day].items[spot.item].title, trip: trip,
                                    day: plan.days[spot.day].date) { hit in
                        change { plan in
                            guard plan.days.indices.contains(spot.day), plan.days[spot.day].items.indices.contains(spot.item) else { return }
                            plan.days[spot.day].items[spot.item].lat = hit.placemark.coordinate.latitude
                            plan.days[spot.day].items[spot.item].lon = hit.placemark.coordinate.longitude
                            plan.days[spot.day].items[spot.item].found = PlanPlaces.line(hit)
                            plan.days[spot.day].items[spot.item].picked = true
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
    private func targets(_ plan: TripPlan, _ trip: Trip, except spot: Spot) -> [String] {
        var keys: Set<String> = [today, TripPlan.dayKey(Date().addingTimeInterval(86400))]
        for d in plan.days where d.date >= today { keys.insert(d.date) }
        var day = max(trip.start, Date())
        while day <= trip.end, keys.count < 16 { keys.insert(TripPlan.dayKey(day)); day = day.addingTimeInterval(86400) }
        let current = plan.days.indices.contains(spot.day) ? plan.days[spot.day].date : ""
        return keys.filter { $0 != current }.sorted()
    }

    private func distance(_ item: TripPlan.Item) -> Double? {
        guard let here, let c = item.coordinate else { return nil }
        return Geo.distanceKm(here.coordinate, c)
    }

    @ViewBuilder
    private func todaySection(_ plan: TripPlan) -> some View {
        let dayIndex = plan.days.firstIndex { $0.date == today }
        let spots: [Spot] = dayIndex.map { d in plan.days[d].items.indices.map { Spot(day: d, item: $0) } } ?? []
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
    private func row(_ item: TripPlan.Item, _ spot: Spot, isToday: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    change { $0.days[spot.day].items[spot.item].done = !item.isDone }
                } label: {
                    Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").font(.title3)
                        .foregroundStyle(item.isDone ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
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
                    } else if item.searched == true, !(item.address ?? "").isEmpty {
                        // only worth a warning when a place was named and the map did not know it
                        Button { fixing = spot } label: {
                            Label("Ort nicht gefunden – antippen zum Suchen", systemImage: "mappin.slash").font(.caption2)
                        }
                        .buttonStyle(.plain).foregroundStyle(.orange)
                    }
                }
            }
            if !item.isDone {
                HStack(spacing: 8) {
                    if let c = item.coordinate {
                        Button { Ride.uber(to: mapItem(item, c), address: item.found ?? item.title) } label: {
                            Label("Uber", systemImage: "car.side.fill")
                        }
                        Button { Maps.route(to: mapItem(item, c)) } label: { Label("Route", systemImage: "location") }
                    }
                    Spacer(minLength: 0)
                    if !isToday {
                        Button { change { $0.move(day: spot.day, item: spot.item, to: today) } } label: {
                            Label("Heute", systemImage: "arrow.up.to.line")
                        }
                    }
                }
                .buttonStyle(.bordered).controlSize(.small).font(.caption)
            }
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                change { plan in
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
                    if searched, hits.isEmpty, !searching { Text("Nichts gefunden. Versuch es mit der Adresse oder dem Namen in der Landessprache.").foregroundStyle(.secondary) }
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
        }
    }

    private func run() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        searching = true
        Task {
            let near = await PlanPlaces.anchor(for: day, trip: trip)
            hits = Array(await PlanPlaces.search(text, near: near).prefix(12))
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
