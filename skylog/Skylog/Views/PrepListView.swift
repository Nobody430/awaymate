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

    @discardableResult
    private func change(_ edit: (inout [PackItem]) -> Void) -> Bool {
        guard var t = store.trips.first(where: { $0.id == tripID }) else { return false }
        var list = t.prep ?? []
        edit(&list)
        t.prep = list
        return store.upsert(t)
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
        "\(trip.startDay.formatted(date: .abbreviated, time: .omitted)) – \(trip.endDay.formatted(date: .abbreviated, time: .omitted)) · " + String(localized: "Reise: \(trip.days) Tage")
    }

    private func addItem() {
        let name = newItem.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if change({ $0.append(PackItem(name: name, category: newGroup.rawValue)) }) { newItem = "" }
    }
}

/// How to connect Claude, ChatGPT or another assistant to the user's own server.
struct AssistantConnectorView: View {
    @State private var on = AssistantConnector.enabled
    @State private var write = AssistantConnector.mayWrite
    @State private var codes = AssistantConnector.shareCodes
    @State private var password = AssistantConnector.password
    @State private var url = AssistantConnector.url
    @State private var confirmed = AssistantConnector.confirmed
    @State private var problem: String?
    @State private var busy = false
    @State private var copied = false
    @State private var confirmRevoke = false

    /// Counted the way the server counts (an emoji is more than one there), or a password the app took for short
    /// enough would be turned down by the server.
    private var tooLong: Bool { password.utf16.count > AssistantConnector.maximumLength }

    private var passwordOK: Bool { password.count >= AssistantConnector.minimumLength && !tooLong }

    /// Applies a change and shows the address only once the server has confirmed it. `resend`: nothing was changed,
    /// the stored setting goes out again with the time it was really set – so that merely opening this page cannot
    /// override what another device set later.
    private func apply(newPassword: String? = nil, revoke: Bool = false, resend: Bool = false) {
        busy = true
        Task {
            if resend {
                problem = await AssistantConnector.send()
            } else {
                problem = await AssistantConnector.set(on: on, write: write, codes: codes, password: newPassword, revoke: revoke)
            }
            on = AssistantConnector.enabled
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
                // Switching the sync off does not switch the connector off at the server: it must stay possible here
                if PushClient.isOwner, on || problem != nil {
                    Section {
                        Toggle("Connector einschalten", isOn: Binding(get: { on }, set: { on = $0; apply() }))
                        if busy { ProgressView() }
                        if let problem {
                            Text(problem).font(.caption).foregroundStyle(.orange)
                            Button("Nochmals senden") { apply(resend: true) }
                        }
                    } footer: {
                        Text("Der Connector ist auf deinem Server noch eingeschaltet: Ein angemeldeter Assistent kann weiter den Stand des letzten Abgleichs lesen. Schalte ihn hier aus, wenn du das nicht willst.")
                    }
                }
            } else {
                Section {
                    SecureField("Connector-Passwort (mind. 10 Zeichen)", text: $password)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if password != AssistantConnector.password {
                        Button("Passwort speichern") { apply(newPassword: password) }.disabled(!passwordOK || busy)
                    }
                    if tooLong {
                        Text("Das Passwort darf höchstens 200 Zeichen lang sein.").font(.caption).foregroundStyle(.orange)
                    }
                } header: {
                    Text("Anmeldung")
                } footer: {
                    Text("Dieses Passwort gibt der Assistent beim Verbinden ein – nur wer es kennt, bekommt Zugriff. Nimm eines, das du sonst nirgends verwendest. Änderst du es, müssen sich alle Assistenten neu anmelden.")
                }
                Section {
                    Toggle("Connector einschalten", isOn: Binding(get: { on }, set: { on = $0; apply() }))
                        .disabled(!passwordOK || password != AssistantConnector.password)
                    if on {
                        Toggle("Der Assistent darf ändern", isOn: Binding(get: { write }, set: { write = $0; apply() }))
                        Toggle("Persönliches mitgeben (Profil, Buchungscodes, Notizen)", isOn: Binding(get: { codes }, set: { codes = $0; apply() }))
                    }
                    if busy { ProgressView() }
                    if let problem {
                        Text(problem).font(.caption).foregroundStyle(.orange)
                        Button("Nochmals senden") { apply(resend: true) }
                    }
                } footer: {
                    Text("Ausgeschaltet gibt der Server nichts heraus. Eingeschaltet kann ein angemeldeter Assistent deine Flüge, Reisen, Unterkünfte und Listen lesen. Mit „darf ändern“ kann er zusätzlich Buchungen, Reisen, Flüge und Listenpunkte eintragen, bearbeiten und löschen; die Änderungen kommen beim nächsten Abgleich aufs iPhone. Mit „Persönliches mitgeben“ sieht er auch dein persönliches Profil und kann es, wenn er ändern darf, ergänzen. Schlüssel und Einstellungen erreicht er nie.")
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
                        Button("Alle Assistenten abmelden", role: .destructive) { confirmRevoke = true }
                    } header: {
                        Text("Adresse des Connectors")
                    } footer: {
                        Text("Die Adresse allein nützt niemandem: Beim Hinzufügen öffnet sich eine Anmeldeseite deines Servers, auf der das Connector-Passwort eingegeben wird.")
                    }
                    Section("Claude") {
                        Text("Auf claude.ai: Einstellungen → Connectors → „Benutzerdefinierten Connector hinzufügen“. Als Name „Awaymate“, als Adresse die kopierte Adresse einfügen. Danach „Verbinden“ wählen und auf der Anmeldeseite das Connector-Passwort eingeben.")
                    }
                    Section("ChatGPT") {
                        Text("In ChatGPT: Einstellungen → Connectors → Entwicklermodus einschalten → Connector erstellen. Adresse einfügen und als Anmeldung „OAuth“ wählen. Die Funktion gibt es nicht in jedem Abo.")
                    }
                    Section {} footer: {
                        Text("Der Assistent arbeitet mit dem Stand des letzten Geräte-Abgleichs. Die Menüs von Claude und ChatGPT ändern sich öfter und können anders heissen. Wer den Connector mit der früheren Geheimadresse verbunden hatte, fügt ihn mit dieser Adresse neu hinzu.")
                    }
                }
            }
        }
        .navigationTitle("Claude & ChatGPT")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .task {
            // a setting the server has not confirmed yet (no connection last time, or an update of the app) is sent again
            if DeviceSync.enabled, AssistantConnector.serverState != nil, !AssistantConnector.confirmed { apply(resend: true) }
        }
        .confirmationDialog("Alle Assistenten abmelden? Sie müssen sich danach mit dem Connector-Passwort neu anmelden.",
                            isPresented: $confirmRevoke, titleVisibility: .visible) {
            Button("Alle abmelden", role: .destructive) { apply(revoke: true) }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}
