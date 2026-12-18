import SwiftUI

/// Redeem an invitation, or see how much of it is used. For guests – nothing here needs explaining.
struct InviteSection: View {
    @State private var text = ""
    @State private var active = Invite.active
    @State private var status: Invite.Status?
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        Section {
            if active {
                LabeledContent("Eingeladen von", value: Invite.host.isEmpty ? Invite.server : Invite.host)
                if let status {
                    LabeledContent("Diesen Monat genutzt", value: String(localized: "\(status.used) von \(status.limit) Abfragen"))
                }
                Button("Einladung entfernen", role: .destructive) {
                    guard Invite.leave() else { problem = PersistenceFailure.keychainMessage; return }
                    problem = nil
                    active = false
                    status = nil
                }
            } else {
                TextField("Einladung einfügen", text: $text, axis: .vertical)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                Button {
                    busy = true
                    Task {
                        problem = await Invite.accept(text)
                        active = Invite.active
                        if active {
                            text = ""
                            PushClient.scheduleSync()
                            status = await Invite.status()
                        }
                        busy = false
                    }
                } label: {
                    HStack {
                        Text("Einlösen")
                        if busy { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
        } header: {
            Text("Einladung")
        } footer: {
            Text(active
                 ? String(localized: "Flugsuche, Live-Status und Mitteilungen laufen über den Server der Person, die dich eingeladen hat. Deine Flüge werden dafür dorthin übermittelt.")
                 : String(localized: "Hat dich jemand zu Awaymate eingeladen? Mit der Einladung bekommst du Flugsuche, Gates, Verspätungen und Mitteilungen, ohne etwas einzurichten."))
        }
        .task { if active { status = await Invite.status() } }
    }
}

/// For the owner of a server: invite family and friends, see what they use, take an invitation back.
struct GuestsView: View {
    struct Guest: Identifiable, Decodable {
        let code: String
        let name: String
        let limit: Int
        let used: Int
        let devices: Int
        var id: String { code }
    }
    private struct Listing: Decodable { let guests: [Guest]; let fa: Bool; let adb: Bool }

    @State private var guests: [Guest] = []
    @State private var name = ""
    @State private var limit = 300
    @State private var problem: String?
    @State private var noKeys = false
    @State private var busy = false

    private func call(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> Data {
        guard PushClient.isOwner, let url = PushClient.endpoint(path) else { throw APIError.notFound }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(PushClient.serverToken)", forHTTPHeaderField: "Authorization")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw APIError.http(code) }
        return data
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            do {
                try await work()
                let listing = try JSONDecoder().decode(Listing.self, from: try await call("GET", "/guests"))
                guests = listing.guests
                noKeys = !listing.fa && !listing.adb
                problem = nil
            } catch {
                problem = String(localized: "Der Server hat nicht geantwortet (\(error.localizedDescription)). Er muss auf dem neuesten Stand sein.")
            }
            busy = false
        }
    }

    private func invitation(_ g: Guest) -> String {
        let link = "awaymate://invite?s=\(PushClient.serverURL.replacingOccurrences(of: "https://", with: ""))&c=\(g.code)"
        return String(localized: "Einladung zu Awaymate: Installiere die App und tippe dann auf diesen Link oder füge ihn in der App unter Einstellungen → Einladung ein:\n\(link)")
    }

    var body: some View {
        Form {
            Section {
                TextField("Name, z.B. Papa", text: $name)
                Stepper("Bis zu \(limit) Abfragen pro Monat", value: $limit, in: 50...3000, step: 50)
                Button("Einladung erstellen") {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    run { _ = try await call("POST", "/guests", ["name": n, "limit": limit]) }
                    name = ""
                }
                .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
            } header: {
                Text("Jemanden einladen")
            } footer: {
                Text("Eingeladene nutzen Flugsuche, Live-Status und Mitteilungen über deinen Server und deine Zugangsschlüssel. Jede Abfrage zählt gegen dein eigenes Kontingent beim Datendienst; mit dem Limit begrenzt du das pro Person. Ein verfolgter Flug braucht am Reisetag etwa 15 bis 40 Abfragen.")
            }
            if noKeys {
                Section { Text("Dein Server kennt noch keinen Zugangsschlüssel für Flugdaten. Öffne die App einmal mit eingetragenen Schlüsseln, damit sie übermittelt werden.").foregroundStyle(.orange) }
            }
            if let problem { Section { Text(problem).foregroundStyle(.orange) } }
            if !guests.isEmpty {
                Section("Eingeladen") {
                    ForEach(guests) { g in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(g.name.isEmpty ? g.code : g.name).font(.headline)
                            Text("\(g.used) von \(g.limit) Abfragen diesen Monat · \(g.devices) Geräte").font(.caption).foregroundStyle(.secondary)
                            HStack {
                                ShareLink(item: invitation(g)) { Label("Einladung senden", systemImage: "square.and.arrow.up") }
                                Spacer()
                                Button("Zurücknehmen", role: .destructive) {
                                    run { _ = try await call("POST", "/guests/" + g.code, ["remove": true]) }
                                }
                            }
                            .buttonStyle(.borderless)
                            .font(.subheadline)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Einladungen")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .task { run {} }
    }
}
