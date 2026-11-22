import SwiftUI

/// What to take care of at home before a trip: mail, plants, freezer … depending on how long you are away.
struct PrepListView: View {
    let tripID: UUID
    @Environment(FlightStore.self) private var flights
    @State private var store = TripStore.shared
    @State private var newItem = ""
    @State private var newGroup = TripPrep.Group.week
    @State private var confirmReset = false
    @State private var sharedPDF: SharedFile?

    private func change(_ edit: (inout [PackItem]) -> Void) {
        guard var t = store.trips.first(where: { $0.id == tripID }) else { return }
        var list = t.prep ?? []
        edit(&list)
        t.prep = list
        store.upsert(t)
    }

    private func fresh(_ trip: Trip) -> [PackItem] {
        TripPrep.items(days: trip.days, abroad: store.flights(for: trip, in: flights).contains { AirportBuffer.isInternational($0) })
    }

    var body: some View {
        if let trip = store.trips.first(where: { $0.id == tripID }) {
            let list = trip.prep ?? []
            let done = list.filter(\.done).count
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: Double(done), total: Double(max(list.count, 1))).tint(Theme.accent)
                        Text("\(done) von \(list.count) erledigt") + Text(verbatim: " · ") + Text("Reise: \(trip.days) Tage")
                    }
                    .font(.subheadline)
                    HStack {
                        Menu {
                            Picker("Wann", selection: $newGroup) {
                                ForEach(TripPrep.Group.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                            }
                        } label: {
                            Image(systemName: newGroup.icon).frame(width: 24)
                        }
                        TextField("Hinzufügen …", text: $newItem).onSubmit(addItem)
                        Button("Hinzufügen", action: addItem).disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .buttonStyle(.borderless)
                }
                ForEach(TripPrep.Group.allCases) { group in
                    let items = list.filter { TripPrep.group($0) == group }
                    if !items.isEmpty {
                        Section {
                            ForEach(items) { item in
                                Button {
                                    change { l in if let i = l.firstIndex(where: { $0.id == item.id }) { l[i].done.toggle() } }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(item.done ? Color.secondary : Theme.accent)
                                        Text(item.name).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary)
                                    }
                                }
                            }
                            .onDelete { idx in
                                let ids = Set(idx.map { items[$0].id })
                                change { $0.removeAll { ids.contains($0.id) } }
                            }
                        } header: {
                            Label(group.label, systemImage: group.icon)
                        }
                    }
                }
                Section {
                    Button { change { l in for i in l.indices { l[i].done = true } } } label: {
                        Label("Alles erledigt", systemImage: "checkmark.circle")
                    }
                    .disabled(done == list.count)
                    Button {
                        let groups = TripPrep.Group.allCases.map { g in (title: g.label, items: list.filter { TripPrep.group($0) == g }) }
                        if let url = ChecklistPDF.make(title: String(localized: "Vor der Abreise – \(trip.name)"), subtitle: subtitle(trip),
                                                       groups: groups, days: trip.days) { sharedPDF = SharedFile(url: url) }
                    } label: { Label("Als PDF drucken oder teilen", systemImage: "printer") }
                    Button("Alle Häkchen entfernen") { change { l in for i in l.indices { l[i].done = false } } }
                        .disabled(done == 0)
                    Button("Liste neu nach Reisedauer erstellen", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Die Liste richtet sich nach der Länge der Reise: je länger du weg bist, desto mehr gehört dazu. Eigene Punkte kannst du oben ergänzen; zum Löschen nach links wischen.")
                }
            }
            .navigationTitle("Vor der Abreise")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if trip.prep == nil {
                    var t = trip
                    t.prep = fresh(trip)
                    store.upsert(t, touch: false)
                }
            }
            .sheet(item: $sharedPDF) { file in ShareSheet(items: [file.url]) }
            .confirmationDialog("Liste neu erstellen? Eigene Punkte und Häkchen gehen verloren.", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Neu erstellen", role: .destructive) { change { $0 = fresh(trip) } }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }

    private func subtitle(_ trip: Trip) -> String {
        "\(trip.start.formatted(date: .abbreviated, time: .omitted)) – \(trip.end.formatted(date: .abbreviated, time: .omitted)) · " + String(localized: "Reise: \(trip.days) Tage")
    }

    private func addItem() {
        let name = newItem.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        change { $0.append(PackItem(name: name, category: newGroup.rawValue)) }
        newItem = ""
    }
}

/// How to connect Claude, ChatGPT or another assistant to the user's own server (read-only).
struct AssistantConnectorView: View {
    @State private var on = AssistantConnector.enabled
    @State private var codes = AssistantConnector.shareCodes
    @State private var url = AssistantConnector.url
    @State private var confirmed = AssistantConnector.confirmed
    @State private var problem: String?
    @State private var busy = false
    @State private var copied = false
    @State private var confirmNew = false

    /// Applies a change and shows the address only once the server has confirmed it.
    private func apply(_ change: @escaping () async -> String?) {
        busy = true
        Task {
            problem = await change()
            on = AssistantConnector.enabled
            codes = AssistantConnector.shareCodes
            url = AssistantConnector.url
            confirmed = AssistantConnector.confirmed
            copied = false
            busy = false
        }
    }

    var body: some View {
        Form {
            if !DeviceSync.enabled {
                Section {
                    Text("Dafür brauchst du deinen eigenen Server und den eingeschalteten Geräte-Abgleich (beides in den Einstellungen unter „Echtzeit-Pushs“). Der Assistent liest die Daten von deinem Server, nicht vom iPhone.")
                }
            } else {
                Section {
                    Toggle("Connector einschalten", isOn: Binding(get: { on }, set: { new in
                        on = new
                        apply { await AssistantConnector.set(on: new, codes: codes) }
                    }))
                    if on {
                        Toggle("Buchungscodes und Notizen mitgeben", isOn: Binding(get: { codes }, set: { new in
                            codes = new
                            apply { await AssistantConnector.set(on: true, codes: new) }
                        }))
                    }
                    if busy { ProgressView() }
                    if let problem {
                        Text(problem).font(.caption).foregroundStyle(.orange)
                        Button("Nochmals senden") { apply { await AssistantConnector.send() } }
                    } else if !on, !busy, !confirmed, AssistantConnector.serverState != nil {
                        Button("Ausschalten nochmals an den Server senden") { apply { await AssistantConnector.send() } }
                    }
                } footer: {
                    Text("Ausgeschaltet gibt der Server nichts heraus. Eingeschaltet kann ein Assistent deine Flüge, Reisen, Unterkünfte und Listen lesen, aber nichts ändern. Buchungscodes, Notizen und der Reiseplan bleiben draussen, solange du sie nicht freigibst: Mit Code und Nachname lässt sich eine Buchung bei der Airline ändern.")
                }
                if on, confirmed, problem == nil, let url {
                    Section {
                        Text(url.absoluteString).font(.footnote.monospaced()).textSelection(.enabled)
                        Button {
                            UIPasteboard.general.string = url.absoluteString
                            copied = true
                        } label: {
                            Label(copied ? String(localized: "Kopiert") : String(localized: "Adresse kopieren"), systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        Button("Neue Adresse erzeugen", role: .destructive) { confirmNew = true }
                    } header: {
                        Text("Adresse des Connectors")
                    } footer: {
                        Text("Behandle diese Adresse wie ein Passwort: Wer sie kennt, kann mitlesen. Mit „Neue Adresse erzeugen“ oder durch Ausschalten wird die alte sofort ungültig.")
                    }
                    Section("Claude") {
                        Text("Auf claude.ai: Einstellungen → Connectors → „Benutzerdefinierten Connector hinzufügen“. Als Name „Awaymate“, als Adresse die kopierte Adresse einfügen. Danach im Chat den Connector einschalten.")
                    }
                    Section("ChatGPT") {
                        Text("In ChatGPT: Einstellungen → Connectors → Entwicklermodus einschalten → Connector erstellen. Adresse einfügen und als Anmeldung „Keine“ wählen. Die Funktion gibt es nicht in jedem Abo.")
                    }
                    Section {} footer: {
                        Text("Der Assistent sieht den Stand des letzten Geräte-Abgleichs: Flüge, Reisen, Buchungen, Packliste und die Liste „Vor der Abreise“. Keys und Dokumente sieht er nicht. Die Menüs von Claude und ChatGPT ändern sich öfter und können anders heissen.")
                    }
                }
            }
        }
        .navigationTitle("Claude & ChatGPT")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .task {
            // a setting the server has not confirmed yet (no connection last time) is sent again
            if DeviceSync.enabled, AssistantConnector.serverState != nil, !AssistantConnector.confirmed {
                apply { await AssistantConnector.send() }
            }
        }
        .confirmationDialog("Neue Adresse erzeugen? Die alte funktioniert dann nicht mehr; du musst die neue bei Claude oder ChatGPT eintragen.",
                            isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Neue Adresse erzeugen", role: .destructive) { apply { await AssistantConnector.renew() } }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}
