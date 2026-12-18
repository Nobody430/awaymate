import SwiftUI
import QuickLook
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Compensation

struct CompensationCard: View {
    let flight: Flight
    @State private var showClaim = false

    var body: some View {
        let r = Compensation.check(flight)
        if r.status != .notEligible || flight.normalizedStatus == .delayed {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: r.status == .eligible ? "eurosign.circle.fill" : "questionmark.circle")
                        .foregroundStyle(r.status == .eligible ? .green : .orange)
                    Text(r.headline).font(.headline)
                }
                ForEach(r.details, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                if r.status == .eligible || r.status == .possible {
                    Button { showClaim = true } label: {
                        Label("Antrag erstellen", systemImage: "doc.text").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .sheet(isPresented: $showClaim) { ClaimView(flight: flight, result: r) }
        }
    }
}

struct ClaimView: View {
    @Environment(\.dismiss) private var dismiss
    let flight: Flight
    let result: Compensation.Result
    @State private var claimant = Compensation.Claimant.saved
    /// The letter in English unless the app is shown in German
    @State private var english = !(Bundle.main.preferredLocalizations.first ?? "de").hasPrefix("de")

    var body: some View {
        NavigationStack {
            Form {
                Section("Deine Angaben") {
                    TextField("Name", text: $claimant.name)
                    TextField("Adresse", text: $claimant.address, axis: .vertical)
                    TextField("E-Mail", text: $claimant.email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    TextField("IBAN", text: $claimant.iban).textInputAutocapitalization(.characters)
                    TextField("Buchungscode", text: $claimant.bookingCode).textInputAutocapitalization(.characters)
                    Stepper("Personen: \(claimant.passengers)", value: $claimant.passengers, in: 1...9)
                }
                Section {
                    Picker("Sprache", selection: $english) {
                        Text("Deutsch").tag(false)
                        Text("English").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(Compensation.letter(flight, claimant, result: result, english: english))
                        .font(.footnote)
                        .textSelection(.enabled)
                } header: {
                    result.exact ? Text("Antrag – Gesamt \(result.amountEUR * claimant.passengers) €")
                                 : Text("Antrag – Gesamt mindestens \(result.amountEUR * claimant.passengers) €")
                } footer: {
                    Text("Am besten über das Online-Formular der Airline einreichen (Text hineinkopieren). Kein Rechtsrat – bei Ablehnung helfen Schlichtungsstellen oder Fluggastportale.")
                }
                Section {
                    ShareLink(item: Compensation.letter(flight, claimant, result: result, english: english)) {
                        Label("Teilen / per Mail senden", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        Safe.copyPrivate(Compensation.letter(flight, claimant, result: result, english: english))
                    } label: { Label("Text kopieren", systemImage: "doc.on.doc") }
                    if let url = URL(string: "https://www.google.com/search?q=\((flight.airlineName ?? flight.number).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")+Entsch%C3%A4digung+Formular+EU261") {
                        Link(destination: url) { Label("Formular der Airline suchen", systemImage: "safari") }
                    }
                }
            }
            .navigationTitle("Entschädigung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .onChange(of: claimant.name) { _, _ in Compensation.Claimant.saved = claimant }
            .onDisappear { Compensation.Claimant.saved = claimant }
        }
    }
}

// MARK: - Public transport

struct TransitCard: View {
    let flight: Flight
    @AppStorage("homeStation") private var home = ""
    @State private var draft = ""
    @AppStorage(AirportBuffer.key) private var bufferSetting = 0
    private var buffer: Int { AirportBuffer.minutes(for: flight) }
    @State private var toAirport: [Transit.Connection] = []
    @State private var fromAirport: [Transit.Connection] = []
    @State private var loading = false
    @State private var error: String?

    @AppStorage("homeAirport") private var homeAirport = ""
    // Only for trips from/to home (abroad the hotel card shows the way)
    private var depStation: String? {
        isHome(flight.departure.code) ? Transit.airportStations[flight.departure.code] : nil
    }
    private var arrStation: String? {
        isHome(flight.arrival.code) ? Transit.airportStations[flight.arrival.code] : nil
    }
    /// The Swiss timetable only helps someone who lives in Switzerland: a visitor landing in Zurich has no home stop there.
    private func isHome(_ airport: String) -> Bool {
        homeAirport.isEmpty ? DestinationCard.homeCountry == "CH" : homeAirport == airport
    }

    var body: some View {
        let showDep = depStation != nil && !flight.isPast && flight.departure.best != nil
        let showArr = arrStation != nil && (flight.arrival.best.map { $0 > Date().addingTimeInterval(-6 * 3600) } ?? false)
        if (showDep || showArr) && flight.normalizedStatus != .canceled {
            VStack(alignment: .leading, spacing: 10) {
                Label("Zug & Bus", systemImage: "tram.fill").font(.headline)
                if home.isEmpty {
                    HStack {
                        TextField("Deine Heimat-Haltestelle (z.B. Frauenfeld)", text: $draft)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.done)
                            .onSubmit { saveHome() }
                        Button("OK") { saveHome() }
                            .buttonStyle(.borderedProminent)
                            .disabled(draft.trimmingCharacters(in: .whitespaces).count < 2)
                    }
                } else {
                    if let depStation, !flight.isPast, let dep = flight.departure.best {
                        Text("Hin: \(home) → \(depStation), Ankunft spätestens \(Fmt.time(dep.addingTimeInterval(-Double(buffer) * 60), flight.departure.tz)) (\(buffer) Min vor Abflug)")
                            .font(.caption).foregroundStyle(.secondary)
                        connections(toAirport, tz: flight.departure.tz)
                    }
                    if let arrStation, let arr = flight.arrival.best, arr > Date().addingTimeInterval(-6 * 3600) {
                        Text("Zurück: \(arrStation) → \(home), ab \(Fmt.time(arr.addingTimeInterval(30 * 60), flight.arrival.tz))")
                            .font(.caption).foregroundStyle(.secondary)
                        connections(fromAirport, tz: flight.arrival.tz)
                    }
                    HStack {
                        Button("Haltestelle ändern") { draft = home; home = "" }.font(.caption)
                        Spacer()
                        Picker("Puffer", selection: $bufferSetting) {
                            ForEach(AirportBuffer.choices, id: \.self) { Text(AirportBuffer.label($0)).tag($0) }
                        }
                        .font(.caption).fixedSize()
                    }
                }
                if loading { ProgressView() }
                if let error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .task(id: "\(home)-\(buffer)-\(flight.departure.best?.timeIntervalSince1970 ?? 0)") { await load() }
        }
    }

    @ViewBuilder
    private func connections(_ list: [Transit.Connection], tz: TimeZone) -> some View {
        if list.isEmpty && !loading && error == nil {
            Text("Keine Verbindungen gefunden.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(list) { c in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Fmt.time(c.departure, tz)) → \(Fmt.time(c.arrival, tz))")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                    Text(c.products.joined(separator: " · ") + (c.transfers > 0 ? String(localized: " · \(c.transfers)× umsteigen") : String(localized: " · direkt")))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let p = c.platform, !p.isEmpty { Text("Gl. \(p)").font(.caption.weight(.medium)) }
            }
        }
    }

    private func saveHome() {
        let v = draft.trimmingCharacters(in: .whitespaces)
        guard v.count >= 2 else { return }
        home = v
    }

    private func load() async {
        guard !home.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            if let depStation, !flight.isPast, let dep = flight.departure.best {
                toAirport = try await Transit.connections(from: home, to: depStation, at: dep.addingTimeInterval(-Double(buffer) * 60), arriveBy: true)
            }
            if let arrStation, let arr = flight.arrival.best, arr > Date().addingTimeInterval(-6 * 3600) {
                fromAirport = try await Transit.connections(from: arrStation, to: home, at: arr.addingTimeInterval(30 * 60), arriveBy: false)
            }
        } catch {
            self.error = String(localized: "Verbindungen nicht verfügbar.")
        }
    }
}

// MARK: - Documents

struct DocumentsCard: View {
    let flightID: UUID
    @State private var files: [URL] = []
    @State private var importing = false
    @State private var photo: PhotosPickerItem?
    @State private var preview: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Dokumente", systemImage: "doc.on.doc").font(.headline)
                Spacer()
                Menu {
                    Button { importing = true } label: { Label("Datei (PDF, Wallet-Pass, …)", systemImage: "doc") }
                    PhotosPicker(selection: $photo, matching: .images) { Label("Foto / Screenshot", systemImage: "photo") }
                } label: { Image(systemName: "plus.circle.fill").font(.title3) }
            }
            if files.isEmpty {
                Text("Boardingpass, Buchungsbestätigung, Hotel … hier ablegen – auch offline verfügbar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(files, id: \.self) { url in
                Button { preview = url } label: {
                    Label(url.lastPathComponent, systemImage: url.pathExtension.lowercased() == "pdf" ? "doc.richtext" : "photo")
                        .lineLimit(1)
                }
                .contextMenu {
                    ShareLink(item: url)
                    Button("Löschen", role: .destructive) { FlightDocs.delete(url); reload() }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .quickLookPreview($preview, in: files)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image, .data], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { urls.forEach { FlightDocs.add($0, to: flightID) } }
            reload()
        }
        .onChange(of: photo) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) { FlightDocs.addImage(data, to: flightID) }
                photo = nil
                reload()
            }
        }
        .onAppear(perform: reload)
    }

    private func reload() { files = FlightDocs.list(flightID) }
}

// MARK: - Trips

/// A trip to open on the navigation stack (its own type, so it is not mistaken for a flight's id).
struct TripLink: Hashable {
    let id: UUID
}

struct TripsView: View {
    @Environment(FlightStore.self) private var flights
    @State private var trips = TripStore.shared
    @State private var editing: Trip?
    @State private var toDelete: [UUID] = []
    @State private var loggingNight = false
    @State private var endingCamp = false
    @State private var campRunning = CampLog.running
    @AppStorage(AppMode.key) private var nerd = false
    @State private var path = NavigationPath()
    @State private var openedCurrent = false

    /// The trip going on today, if any: opened straight away when the app starts.
    private var currentTrip: Trip? {
        trips.trips.filter { $0.isOn }.min { $0.lastDay < $1.lastDay }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                // once someone travels by camper, logging tonight's place is the first thing on the page
                if BookingStore.shared.bookings.contains(where: { $0.camp != nil }) {
                    Section {
                        Button { loggingNight = true } label: { Label("Heute Nacht hier", systemImage: "tent.fill").font(.headline) }
                        if campRunning {
                            Button { endingCamp = true } label: { Label("Camping-Reise beenden", systemImage: "flag.checkered") }
                        }
                    }
                }
                let suggestions = trips.suggestions(from: flights)
                if !suggestions.isEmpty {
                    Section("Vorschläge aus deinen Flügen") {
                        ForEach(suggestions) { t in
                            Button {
                                trips.upsert(t)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(t.name).font(.headline)
                                        Text("\(t.startDay.formatted(date: .abbreviated, time: .omitted)) – \(t.endDay.formatted(date: .abbreviated, time: .omitted))")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle")
                                }
                            }
                        }
                    }
                }
                Section("Reisen") {
                    if trips.trips.isEmpty { Text("Noch keine Reisen.").foregroundStyle(.secondary) }
                    ForEach(trips.trips) { t in
                        NavigationLink(value: TripLink(id: t.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name).font(.headline)
                                Text("\(t.startDay.formatted(date: .abbreviated, time: .omitted)) – \(t.endDay.formatted(date: .abbreviated, time: .omitted)) · \(t.days) Tage · \(trips.flights(for: t, in: flights).count) Flüge · Packliste \(t.packing.filter(\.done).count)/\(t.packing.count)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { toDelete = $0.map { trips.trips[$0].id } }
                }
            }
            .navigationTitle("Reisen")
            // both destinations belong to the stack itself: declared inside a pushed page, opening a flight from a
            // trip showed the list again and the flight only after going back
            .navigationDestination(for: TripLink.self) { TripDetailView(tripID: $0.id) }
            .navigationDestination(for: UUID.self) { FlightDetailView(flightID: $0) }
            .task(id: flights.flights.count) { trips.createFromFlights(flights) }
            .task {
                guard !openedCurrent else { return }
                openedCurrent = true
                if path.isEmpty, let t = currentTrip { path.append(TripLink(id: t.id)) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { if nerd || MailBox.isConnected { MailSyncButton() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { editing = Trip(name: "", start: TripDay.stored(TripDay.today), end: TripDay.stored(TripDay.today + 7)) } label: {
                            Label("Neue Reise", systemImage: "suitcase")
                        }
                        Button { loggingNight = true } label: { Label("Heute Nacht hier (Camping)", systemImage: "tent") }
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                }
            }
            .sheet(item: $editing) { t in TripEditor(trip: t) }
            .sheet(isPresented: $loggingNight, onDismiss: { campRunning = CampLog.running }) { CampNightView() }
            .onAppear { campRunning = CampLog.running }
            .confirmationDialog("Die Camping-Reise endet mit der letzten eingetragenen Nacht. Die nächste Nacht, die du einträgst, beginnt eine neue Reise.",
                                isPresented: $endingCamp, titleVisibility: .visible) {
                Button("Camping-Reise beenden") { CampLog.end(); campRunning = CampLog.running }
            }
            .confirmationDialog("Reise wirklich löschen?", isPresented: Binding(get: { !toDelete.isEmpty }, set: { if !$0 { toDelete = [] } }),
                                titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { trips.delete(toDelete); toDelete = [] }
            } message: {
                Text("Reiseplan und Packliste gehen verloren. Die Flüge bleiben erhalten.")
            }
        }
    }
}

struct TripEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FlightStore.self) private var flights
    @State var trip: Trip
    /// The trip as this sheet first showed it. Saving writes only what was changed here.
    @State private var original: Trip? = nil

    private func abroad(_ t: Trip) -> Bool { TripStore.shared.flights(for: t, in: flights).contains { AirportBuffer.isInternational($0) } }

    // The pickers show and take a day in the phone's time zone; the trip keeps it as a calendar day (see TripDay).
    private var from: Binding<Date> {
        Binding(get: { trip.startDay }, set: { trip.start = TripDay.stored(local: $0) })
    }
    private var to: Binding<Date> {
        Binding(get: { trip.endDay }, set: { trip.end = TripDay.stored(local: $0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name (z.B. Buenos Aires)", text: $trip.name)
                DatePicker("Von", selection: from, displayedComponents: .date)
                DatePicker("Bis", selection: to, in: trip.startDay..., displayedComponents: .date)
                TextField("Notizen (Hotel, Adresse, …)", text: $trip.notes, axis: .vertical)
            }
            .navigationTitle("Reise")
            .onAppear { if original == nil { original = trip } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        // the "Bis" picker only shows a day from the start on – it does not correct what is stored
                        if trip.end < trip.start { trip.end = trip.start }
                        let before = original ?? trip
                        // Only what this sheet edits is written. The trip as it is stored now can carry a newer plan,
                        // list or tick (another device, an assistant) than the copy the sheet started from.
                        let current = TripStore.shared.trips.first(where: { $0.id == trip.id })
                        // A trip removed while its editor was open must not be recreated on save.
                        if current == nil, DeviceSync.deleted[trip.id.uuidString] != nil { dismiss(); return }
                        var kept = current ?? trip
                        if trip.name != before.name { kept.name = trip.name }
                        if trip.start != before.start { kept.start = trip.start }
                        if trip.end != before.end { kept.end = trip.end }
                        if trip.notes != before.notes { kept.notes = trip.notes }
                        if kept.end < kept.start { kept.end = kept.start }
                        // a longer trip needs more preparation: add what this change brings, never remove anything –
                        // and never put back what was deleted from the list
                        if let prep = kept.prep {
                            let had = Set(TripPrep.items(days: before.days, abroad: abroad(before)).map(\.name))
                            let names = Set(prep.map(\.name))
                            let more = TripPrep.items(days: kept.days, abroad: abroad(kept)).filter { !had.contains($0.name) && !names.contains($0.name) }
                            kept.prep = prep + more
                        }
                        if TripStore.shared.upsert(kept) { dismiss() }
                    }
                    .disabled(trip.name.isEmpty)
                }
            }
        }
    }
}

struct TripDetailView: View {
    @Environment(FlightStore.self) private var flights
    @State private var store = TripStore.shared
    let tripID: UUID
    @State private var editing = false
    @State private var bookingStore = BookingStore.shared
    @State private var editingBooking: TravelBooking?
    @State private var addingBooking = false
    @State private var addingCamp = false
    @State private var showingAddress: TravelBooking?
    @AppStorage(AppMode.key) private var nerd = false
    @State private var notesOpen = false
    /// What is already behind us on the timeline stays folded until asked for
    @State private var showPast = false
    @State private var jumped = false

    /// Bold, italics and links as written (Markdown), line breaks kept.
    private static func formatted(_ text: String) -> AttributedString {
        guard var out = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else { return AttributedString(text) }
        // notes can come from an assistant: a link only stays tappable when it is an ordinary web link
        for run in out.runs { if let link = run.link, !Safe.web(link) { out[run.range].link = nil } }
        return out
    }

    /// The camper nights of the trip in one place: what they add up to, each place to open or delete, and one to add.
    @ViewBuilder
    private func campSection(_ trip: Trip, _ nights: [TravelBooking]) -> some View {
        if !nights.isEmpty || bookingStore.bookings.contains(where: { $0.camp != nil }) {
            Section {
                if !nights.isEmpty {
                    let total = nights.reduce(0) { $0 + $1.nights }
                    let km = nights.compactMap { $0.driveKm }.reduce(0, +)
                    Label(km > 0 ? String(localized: "\(total) Nächte · \(nights.count) Plätze · \(Fmt.km(km)) gefahren")
                                 : String(localized: "\(total) Nächte · \(nights.count) Plätze"), systemImage: "tent.fill")
                        .font(.subheadline.weight(.semibold))
                }
                ForEach(nights.sorted { $0.start < $1.start }) { b in
                    Button { editingBooking = b } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.name).foregroundStyle(.primary)
                            Text([CampKind(rawValue: b.camp ?? "")?.label ?? "", b.city,
                                  b.startDay.formatted(.dateTime.day().month(.abbreviated)), String(localized: "\(b.nights) Nächte")]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    let sorted = nights.sorted { $0.start < $1.start }
                    bookingStore.delete(offsets.map { sorted[$0].id })
                }
                Button { addingCamp = true } label: { Label("Campingnacht hinzufügen", systemImage: "plus") }
            } header: {
                Text("Camping")
            } footer: {
                if !nights.isEmpty { Text("Antippen zum Ändern, nach links wischen zum Löschen.") }
            }
        }
    }

    @ViewBuilder private func timelineRow(_ row: TripRow) -> some View {
        Group {
            switch row {
            case .leg(let leg):
                TripLegRow(leg: leg)
            case .step(.flight(let f)):
                // invisible link: the card keeps its full width, without the list's arrow next to it
                FlightCard(flight: f)
                    .background(NavigationLink("", value: f.id).opacity(0))
            case .step(.booking(let b)):
                Button { editingBooking = b } label: { StayCard(booking: b) }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button(role: .destructive) { bookingStore.delete([b.id]) } label: {
                            Label("Löschen", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button { showingAddress = b } label: { Label("Adresse zeigen", systemImage: "textformat.size") }
                            .tint(Theme.accent)
                    }
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    var body: some View {
        if let trip = store.trips.first(where: { $0.id == tripID }) {
            ScrollViewReader { proxy in
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "calendar").font(.title2).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(trip.days) Tage · \(trip.nights) Nächte").font(.headline)
                            Text("\(trip.startDay.formatted(date: .abbreviated, time: .omitted)) – \(trip.endDay.formatted(date: .abbreviated, time: .omitted))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Erster und letzter Reisetag mitgezählt.")
                }
                if !trip.notes.isEmpty {
                    // folded by default: notes can be long (an assistant writes whole paragraphs), and the timeline matters more
                    Section {
                        DisclosureGroup(isExpanded: $notesOpen) {
                            Text(Self.formatted(trip.notes)).font(.subheadline).textSelection(.enabled)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("Notizen", systemImage: "note.text")
                                if !notesOpen {
                                    Text(trip.notes.split(separator: "\n").first.map(String.init) ?? "")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                }
                let tripFlights = store.flights(for: trip, in: flights)
                let tripBookings = bookingStore.bookings(for: trip)
                TripHintsSection(tripID: trip.id, issues: TripCheck.issues(trip: trip, flights: tripFlights, bookings: tripBookings))
                campSection(trip, tripBookings.filter { $0.camp != nil })
                Section("Reiseplan") {
                    NavigationLink { TripPlanView(tripID: trip.id) } label: {
                        let todayKey = TripPlan.dayKey()
                        let open = (trip.plan?.days ?? []).filter { $0.date == todayKey }.flatMap(\.items).filter { !$0.isDone }.count
                        Label(open > 0 ? String(localized: "Heute \(open) offen") : String(localized: "Plan und Orte"), systemImage: "map")
                    }
                    if trip.plan == nil, nerd, AssistantConnector.enabled {
                        Text("Bitte deinen Assistenten im Chat um einen Plan für diese Reise. Er erscheint dann hier. Eigene Orte kannst du auch selbst hinzufügen.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Ablauf") {
                    let rows = TripRow.rows(TripStep.timeline(flights: tripFlights, bookings: tripBookings))
                    if rows.isEmpty { Text("Keine Flüge in diesem Zeitraum.").foregroundStyle(.secondary) }
                    let past = TripRow.pastCount(rows)
                    if past > 0 {
                        Button { withAnimation { showPast.toggle() } } label: {
                            Label(showPast ? String(localized: "Vergangenes einklappen") : String(localized: "\(past) vergangene Einträge zeigen"),
                                  systemImage: showPast ? "chevron.up" : "chevron.down")
                                .font(.subheadline)
                        }
                    }
                    ForEach(showPast ? rows : rows.dropFirst(past).filter { !$0.isDrivenLeg }) { row in
                        timelineRow(row)
                    }
                    Button { addingBooking = true } label: {
                        Label("Unterkunft oder Buchung hinzufügen", systemImage: "plus")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Theme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                TripShareSection(trip: trip, calendar: TripCalendarFile.make(trip: trip, flights: tripFlights, bookings: tripBookings))
                TripAssistantSection(trip: trip, flights: tripFlights, bookings: tripBookings)
                Section {
                    let countries = CountryInfoView.countries(of: tripFlights)
                    if !countries.isEmpty {
                        NavigationLink {
                            CountryInfoView(countries: countries, homeTZ: tripFlights.first?.departure.tz ?? .current)
                        } label: {
                            HStack {
                                Label("Landesinfo", systemImage: "globe.europe.africa")
                                Spacer()
                                Text(countries.map { CountryInfo.name($0.code) }.joined(separator: ", "))
                                    .foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    NavigationLink { PrepListView(tripID: trip.id) } label: {
                        HStack {
                            Label("Vor der Abreise", systemImage: "house")
                            Spacer()
                            if let prep = trip.prep { Text(verbatim: "\(prep.filter(\.done).count)/\(prep.count)").foregroundStyle(.secondary) }
                        }
                    }
                    NavigationLink { PackingListView(tripID: trip.id) } label: {
                        HStack {
                            Label("Packliste", systemImage: "checklist")
                            Spacer()
                            Text("\(trip.packing.filter(\.done).count)/\(trip.packing.count)").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .task {
                // while the trip is on, go straight to what comes next on the timeline
                guard !jumped else { return }
                jumped = true
                guard trip.isOn else { return }
                let rows = TripRow.rows(TripStep.timeline(flights: store.flights(for: trip, in: flights), bookings: bookingStore.bookings(for: trip)))
                guard let next = rows.dropFirst(TripRow.pastCount(rows)).first else { return }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation { proxy.scrollTo(next.id, anchor: .top) }
            }
            }
            .navigationTitle(trip.name)
            .onAppear {
                // the checklist for home exists from the start, so its count shows without opening it first
                if trip.prep == nil, !trip.isOver {
                    var t = trip
                    t.prep = TripPrep.items(days: t.days, abroad: store.flights(for: t, in: flights).contains { AirportBuffer.isInternational($0) })
                    store.upsert(t, touch: false)
                }
            }
            .toolbar { Button("Bearbeiten") { editing = true } }
            .sheet(isPresented: $editing) { TripEditor(trip: trip) }
            .sheet(item: $editingBooking) { BookingEditor(booking: $0) }
            .sheet(isPresented: $addingCamp) { BookingEditor(start: min(max(trip.startDay, Date()), trip.endDay), camp: true) }
            .sheet(item: $showingAddress) { AddressCardView(booking: $0) }
            .sheet(isPresented: $addingBooking) { BookingEditor(start: trip.isOn ? Date() : trip.startDay) }
        }
    }
}
