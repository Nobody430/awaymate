import SwiftUI

/// The day-by-day plan of a trip. It is written by the user's assistant through the connector; the app shows it.
struct TripPlanView: View {
    @State private var store = TripStore.shared
    @State private var confirmRemove = false
    let tripID: UUID

    var body: some View {
        if let trip = store.trips.first(where: { $0.id == tripID }), let plan = trip.plan, !plan.isUsable {
            ContentUnavailableView {
                Label("Plan ist leer", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Der Plan hat keinen Inhalt. Bitte deinen Assistenten im Chat, ihn neu zu schreiben.")
            } actions: {
                Button("Plan entfernen", role: .destructive) {
                    var t = trip
                    t.plan = nil
                    store.upsert(t)
                }
            }
        } else if let trip = store.trips.first(where: { $0.id == tripID }), let plan = trip.plan {
            List {
                if !plan.summary.isEmpty { Section { Text(plan.summary) } }
                ForEach(plan.days, id: \.self) { day in
                    Section {
                        ForEach(day.items, id: \.self) { item in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: icon(item.kind)).frame(width: 24).foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(item.title).font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Text(item.time).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text(item.description).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("\(dayLabel(day.date)) · \(day.title)")
                    }
                }
                if !plan.tips.isEmpty {
                    Section("Tipps") {
                        ForEach(plan.tips, id: \.self) { Label($0, systemImage: "lightbulb").font(.subheadline) }
                    }
                }
                if !plan.budget.isEmpty { Section("Budget") { Text(plan.budget) } }
                if !plan.packing.isEmpty { Section {
                    ForEach(plan.packing, id: \.self) { Text($0) }
                    Button("Zur Packliste hinzufügen") {
                        var t = trip
                        let existing = Set(t.packing.map { $0.name.lowercased() })
                        t.packing += plan.packing.filter { !existing.contains($0.lowercased()) }.map { PackItem(name: $0) }
                        store.upsert(t)
                    }
                } header: { Text("Packliste-Vorschläge") } }
                Section {
                    Button("Plan entfernen", role: .destructive) { confirmRemove = true }
                } footer: {
                    Text("Ein Vorschlag deines Assistenten – Öffnungszeiten, Preise und Sicherheitslage vor Ort prüfen. Ändern lässt du ihn im Chat.")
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
            .toolbar {
                if ObsidianVault.isConnected {
                    Button {
                        _ = try? ObsidianVault.write(name: "\(trip.name) – Reiseplan", markdown: PackingAI.planMarkdown(trip: trip, plan: plan))
                    } label: { Image(systemName: "square.and.arrow.down") }
                }
                ShareLink(item: shareText(trip.name, plan)) { Image(systemName: "square.and.arrow.up") }
            }
        }
    }

    private func icon(_ kind: String) -> String {
        ["sight": "building.columns", "food": "fork.knife", "activity": "figure.hiking", "transport": "tram",
         "relax": "sun.max", "nightlife": "music.note", "shopping": "bag"][kind] ?? "mappin"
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

struct BookingRow: View {
    let booking: TravelBooking
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: booking.kind.icon).frame(width: 30, height: 30).background(Theme.card, in: Circle())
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
