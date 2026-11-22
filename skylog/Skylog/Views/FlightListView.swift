import SwiftUI

struct FlightListView: View {
    @Environment(FlightStore.self) private var store
    @State private var showAdd = false
    @State private var showImport = false
    @State private var showCalendar = false
    @AppStorage(AppMode.key) private var nerd = false
    @State private var sharedPDF: SharedFile?
    @State private var segment = 0
    @State private var toDelete: [UUID] = []
    @State private var exporting = false

    var body: some View {
        NavigationStack {
            let items = segment == 0 ? store.upcoming : store.past
            List {
                Picker("Ansicht", selection: $segment) {
                    Text("Anstehend").tag(0)
                    Text("Vergangen").tag(1)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if !store.pending.isEmpty {
                    Section {
                        ForEach(store.pending) { f in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(f.number) · \(f.departure.code) → \(f.arrival.code)").font(.headline)
                                Text("\(f.departure.displayCity) → \(f.arrival.displayCity) · \(Fmt.day(f.sortDate, f.departure.tz))")
                                    .font(.caption).foregroundStyle(.secondary)
                                if let old = f.replacesID.flatMap(store.flight) {
                                    Text("Umbuchung: ersetzt \(old.number) vom \(Fmt.day(old.sortDate, old.departure.tz))")
                                        .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                                }
                                HStack {
                                    Button(f.replacesID == nil ? String(localized: "Hinzufügen") : String(localized: "Ersetzen")) { store.acceptPending(f.id) }
                                        .buttonStyle(.borderedProminent)
                                    Button("Ignorieren", role: .destructive) { store.ignorePending(f.id) }
                                        .buttonStyle(.bordered)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Label("Neu in deinen Mails gefunden", systemImage: "envelope.badge")
                    }
                }

                if items.isEmpty {
                    ContentUnavailableView {
                        Label(segment == 0 ? String(localized: "Keine anstehenden Flüge") : String(localized: "Noch keine Flüge"), systemImage: "airplane.departure")
                    } description: {
                        Text(FlightData.isConfigured ? String(localized: "Tippe auf + und gib deine Flugnummer ein.")
                             : String(localized: "Trag deinen ersten Flug ein oder übernimm ihn aus dem Kalender."))
                    } actions: {
                        if segment == 0 {
                            Button("Flug eintragen") { showAdd = true }.buttonStyle(.borderedProminent)
                            Button("Aus Kalender übernehmen") { showCalendar = true }.buttonStyle(.bordered)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                ForEach(items) { flight in
                    NavigationLink(value: flight.id) {
                        FlightCard(flight: flight)
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }
                .onDelete { offsets in
                    toDelete = offsets.map { items[$0].id }
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Flüge")
            .navigationDestination(for: UUID.self) { id in
                FlightDetailView(flightID: id)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack {
                        if nerd || MailBox.isConnected { MailSyncButton() }
                        if !items.isEmpty {
                            Button {
                                Task {
                                    exporting = true
                                    defer { exporting = false }
                                    if let url = await FlightPDF.make(items) { sharedPDF = SharedFile(url: url) }
                                }
                            } label: {
                                if exporting { ProgressView() } else { Image(systemName: "square.and.arrow.up") }
                            }
                            .disabled(exporting)
                        }
                        if store.isRefreshing { ProgressView() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showAdd = true } label: { Label("Flug hinzufügen", systemImage: "airplane") }
                        Button { showCalendar = true } label: { Label("Aus Kalender übernehmen", systemImage: "calendar") }
                        if nerd { Button { showImport = true } label: { Label("Aus E-Mails importieren", systemImage: "envelope") } }
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                }
            }
            .refreshable { await store.refreshActive(force: true) }
            .confirmationDialog("Flug wirklich löschen?", isPresented: Binding(get: { !toDelete.isEmpty }, set: { if !$0 { toDelete = [] } }),
                                titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { store.delete(toDelete); toDelete = [] }
            } message: {
                Text("Notizen, Sitzplatz und Dokumente dieses Flugs gehen verloren.")
            }
            .sheet(isPresented: $showAdd) { AddFlightView() }
            .sheet(isPresented: $showImport) { ImportView() }
            .sheet(isPresented: $showCalendar) { CalendarImportSheet() }
            .sheet(item: $sharedPDF) { file in
                ShareSheet(items: [file.url]).presentationDetents([.medium, .large])
            }
        }
    }
}
