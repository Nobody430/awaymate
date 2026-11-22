import SwiftUI

/// The packing list of a trip on its own page, grouped by category.
struct PackingListView: View {
    let tripID: UUID
    @Environment(FlightStore.self) private var flights
    @State private var store = TripStore.shared
    @State private var bookingStore = BookingStore.shared
    @AppStorage("packHideDone") private var hideDone = false
    @State private var newItem = ""
    @State private var newCategory = PackCategory.other
    @State private var busy = false
    @State private var message: String?
    @State private var confirmReset = false
    @AppStorage(AppMode.key) private var nerd = false
    private var smart: Bool { nerd || AIClient.hasKey }
    @State private var sharedPDF: SharedFile?

    private func change(_ edit: (inout Trip) -> Void) {
        guard var t = store.trips.first(where: { $0.id == tripID }) else { return }
        edit(&t)
        store.upsert(t)
    }

    var body: some View {
        if let trip = store.trips.first(where: { $0.id == tripID }) {
            let done = trip.packing.filter(\.done).count
            let missing = missingEssentials(trip)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: Double(done), total: Double(max(trip.packing.count, 1))).tint(Theme.accent)
                        Text("\(done) von \(trip.packing.count) eingepackt") + Text(verbatim: " · ") + Text("Reise: \(trip.days) Tage")
                    }
                    .font(.subheadline)
                    HStack {
                        Menu {
                            Picker("Kategorie", selection: $newCategory) {
                                ForEach(PackCategory.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                            }
                        } label: {
                            Image(systemName: newCategory.icon).frame(width: 24)
                        }
                        TextField("Hinzufügen …", text: $newItem).onSubmit(addItem)
                        Button("Hinzufügen", action: addItem).disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .buttonStyle(.borderless)
                    Toggle("Eingepacktes ausblenden", isOn: $hideDone)
                }
                ForEach(PackCategory.allCases) { category in
                    let all = trip.packing.filter { $0.group == category }
                    let shown = hideDone ? all.filter { !$0.done } : all
                    if !all.isEmpty {
                        Section {
                            ForEach(shown) { item in row(item, days: trip.days) }
                                .onDelete { idx in
                                    let ids = Set(idx.map { shown[$0].id })
                                    change { $0.packing.removeAll { ids.contains($0.id) } }
                                }
                            if shown.isEmpty { Label("Alles eingepackt", systemImage: "checkmark").foregroundStyle(.secondary).font(.subheadline) }
                        } header: {
                            HStack {
                                Label(category.label, systemImage: category.icon)
                                Spacer()
                                Text(verbatim: "\(all.filter(\.done).count)/\(all.count)")
                            }
                        }
                    }
                }
                Section {
                    if !missing.isEmpty {
                        Button {
                            change { $0.packing += missing }
                        } label: { Label("Meine \(missing.count) persönlichen Dinge ergänzen", systemImage: "person.badge.plus") }
                    }
                    // the AI helpers only where an AI is set up (or in nerd mode, where the way to set it up is shown)
                    if smart, TravelProfile.isEmpty {
                        NavigationLink { TravelQuizView() } label: { Label("Reiseprofil ausfüllen", systemImage: "person.text.rectangle") }
                    }
                    if smart {
                        Button {
                            Task { await personalPacking(trip) }
                        } label: {
                            HStack {
                                Label("Passend zu dieser Reise ergänzen (KI)", systemImage: "sparkles")
                                if busy { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(busy || !AIClient.hasKey)
                    }
                    if ObsidianVault.isConnected {
                        Button {
                            do {
                                let path = try ObsidianVault.write(name: "\(trip.name) – Packliste", markdown: PackingAI.markdown(trip: trip))
                                message = String(localized: "In Obsidian gespeichert: \(path)")
                            } catch { message = error.localizedDescription }
                        } label: { Label("Packliste in Obsidian speichern", systemImage: "square.and.arrow.down") }
                    }
                    if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                } footer: {
                    if smart {
                        Text("Im Reiseprofil (Einstellungen) sagst du der App einmal, was du immer brauchst. Die KI ergänzt dazu, was zu Ziel, Wetter und Dauer dieser Reise passt. Zum Löschen eines Punkts nach links wischen.")
                    } else {
                        Text("Zum Löschen eines Punkts nach links wischen.")
                    }
                }
                Section {
                    Button { change { t in for i in t.packing.indices { t.packing[i].done = true } } } label: {
                        Label("Alles eingepackt", systemImage: "checkmark.circle")
                    }
                    .disabled(done == trip.packing.count)
                    Button {
                        let groups = PackCategory.allCases.map { c in (title: c.label, items: trip.packing.filter { $0.group == c }) }
                        let subtitle = "\(trip.start.formatted(date: .abbreviated, time: .omitted)) – \(trip.end.formatted(date: .abbreviated, time: .omitted)) · " + String(localized: "Reise: \(trip.days) Tage")
                        if let url = ChecklistPDF.make(title: String(localized: "Packliste – \(trip.name)"), subtitle: subtitle, groups: groups, days: trip.days) {
                            sharedPDF = SharedFile(url: url)
                        }
                    } label: { Label("Als PDF drucken oder teilen", systemImage: "printer") }
                    Button("Alle Häkchen entfernen") {
                        change { t in for i in t.packing.indices { t.packing[i].done = false } }
                    }
                    .disabled(done == 0)
                    Button("Standardliste wiederherstellen", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("„Standardliste wiederherstellen“ löscht alle eigenen und von der KI ergänzten Punkte.")
                }
            }
            .navigationTitle("Packliste")
            .sheet(item: $sharedPDF) { file in ShareSheet(items: [file.url]) }
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Packliste auf die Standardliste zurücksetzen?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Zurücksetzen", role: .destructive) { change { $0.packing = Trip.defaultPacking() } }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }

    private func row(_ item: PackItem, days: Int) -> some View {
        Button {
            change { t in
                if let i = t.packing.firstIndex(where: { $0.id == item.id }) { t.packing[i].done.toggle() }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.done ? Color.secondary : Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary)
                    let detail = [item.perDay == true ? String(localized: "für \(days) Tage") : nil, item.note].compactMap { $0 }.filter { !$0.isEmpty }
                    if !detail.isEmpty {
                        Text(detail.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if item.personal == true { Image(systemName: "person.fill").font(.caption2).foregroundStyle(.tertiary) }
            }
        }
    }

    /// Things from the travel profile that are not on this list yet.
    private func missingEssentials(_ trip: Trip) -> [PackItem] {
        let existing = Set(trip.packing.map { $0.name.lowercased() })
        return TravelProfile.packItems.filter { !existing.contains($0.name.lowercased()) }
    }

    private func personalPacking(_ trip: Trip) async {
        busy = true
        defer { busy = false }
        do {
            let items = try await PackingAI.generate(trip: trip, flights: store.flights(for: trip, in: flights),
                                                     bookings: bookingStore.bookings(for: trip))
            var added = 0
            change { t in
                let existing = Set(t.packing.map { $0.name.lowercased() })
                let new = items.filter { !existing.contains($0.name.lowercased()) }
                t.packing += new.map { PackItem(name: $0.name, category: $0.category, note: $0.reason, perDay: $0.perDay ? true : nil) }
                added = new.count
            }
            message = String(localized: "\(added) Punkte hinzugefügt") + (PersonalProfile.text.isEmpty ? String(localized: " (Tipp: Reiseprofil in den Einstellungen ausfüllen).") : ".")
        } catch {
            message = error.localizedDescription
        }
    }

    private func addItem() {
        let name = newItem.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        change { $0.packing.append(PackItem(name: name, category: newCategory.rawValue)) }
        newItem = ""
    }
}
