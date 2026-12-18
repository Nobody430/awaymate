import SwiftUI
import UserNotifications

/// Two ways to use the app. Simple: works after installing, with nothing to set up and no technical words.
/// Nerd: everything, with one's own keys, mail import, server and connector.
enum AppMode {
    static let key = "nerdMode"

    static var nerd: Bool { UserDefaults.standard.bool(forKey: key) }
    static var welcomed: Bool { UserDefaults.standard.bool(forKey: "welcomed") }

    /// First start of a build that knows the modes: whoever already entered keys stays in nerd mode and is not
    /// greeted again; a fresh install starts simple.
    static func decide(hasFlights: Bool) {
        let d = UserDefaults.standard
        guard d.object(forKey: key) == nil else { return }
        let keys = ["apiKey", "flightawareKey", "anthropicKey", "openaiKey", "outlookClientID", "pushServerToken"]
        let configured = keys.contains { !Secrets.get($0).isEmpty }
        d.set(configured, forKey: key)
        if configured || hasFlights { d.set(true, forKey: "welcomed") }
    }
}

extension AirportLookup {
    struct Match: Identifiable {
        let code: String
        let info: Info
        var id: String { code }
        var title: String { [info.city, info.name].compactMap { $0 }.first ?? code }
    }

    /// Cities people type in German and how the airport list spells them.
    private static let german: [String: String] = [
        "wien": "vienna", "mailand": "milan", "rom": "rome", "venedig": "venice", "lissabon": "lisbon", "kopenhagen": "copenhagen",
        "prag": "prague", "warschau": "warsaw", "athen": "athens", "brussel": "brussels", "genf": "geneva", "munchen": "munich",
        "koln": "cologne", "nizza": "nice", "florenz": "florence", "neapel": "naples", "moskau": "moscow", "kairo": "cairo",
        "peking": "beijing", "tokio": "tokyo", "kapstadt": "cape town", "belgrad": "belgrade", "bukarest": "bucharest",
        "mexiko-stadt": "mexico city", "neu-delhi": "delhi", "sevilla": "seville", "krakau": "krakow", "turin": "turin",
    ]

    private static func plain(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    /// Searchable copy of the bundled list: only airports with a three-letter code and a city.
    private static let searchable: [(code: String, city: String, name: String, info: Info)] = {
        bundledCodes.compactMap { code in
            guard code.count == 3, let info = bundledInfo(code), let city = info.city, !city.isEmpty else { return nil }
            return (code, plain(city), plain(info.name ?? ""), info)
        }
    }()

    /// Airports for what was typed: a city ("Zürich", "Wien"), an airport name or a three-letter code.
    static func search(_ text: String, limit: Int = 6) -> [Match] {
        var q = plain(text.trimmingCharacters(in: .whitespaces))
        guard q.count >= 2 else { return [] }
        if let english = german[q] { q = english }
        var exact: [Match] = [], starts: [Match] = [], contains: [Match] = []
        for a in searchable {
            let m = Match(code: a.code, info: a.info)
            if a.code.lowercased() == q { exact.append(m) }
            else if a.city.hasPrefix(q) { starts.append(m) }
            else if q.count >= 4, a.name.contains(q) || a.city.contains(q) { contains.append(m) }
        }
        // the main airport of a city first: its name usually carries "International" or the city itself
        func rank(_ m: Match) -> Int {
            let n = plain(m.info.name ?? "")
            return n.contains("international") ? 0 : n.contains(plain(m.info.city ?? "")) ? 1 : 2
        }
        starts.sort { rank($0) != rank($1) ? rank($0) < rank($1) : $0.title.count < $1.title.count }
        return Array((exact + starts + contains).prefix(limit))
    }
}

/// Pick an airport by typing a city. Shows the choice with its code once made.
struct AirportPickerField: View {
    let title: String
    @Binding var code: String
    @State private var text = ""

    var body: some View {
        if code.count == 3, let info = AirportLookup.bundledInfo(code) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.city ?? info.name ?? code).font(.headline)
                    if let name = info.name { Text(name).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                Text(code).font(.subheadline.monospaced()).foregroundStyle(.secondary)
                Button { code = ""; text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.borderless)
            }
        } else {
            TextField(title, text: $text).autocorrectionDisabled()
            ForEach(AirportLookup.search(text)) { m in
                Button { code = m.code } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.info.city ?? m.code).foregroundStyle(.primary)
                            if let name = m.info.name { Text(name).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer()
                        Text(m.code).font(.subheadline.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Shown once after installing: who you are, where you start from, and whether the app may send notifications.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("passengerName") private var name = ""
    @AppStorage("homeAirport") private var home = ""
    @State private var asked = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Willkommen bei Awaymate").font(.largeTitle.bold())
                        Text("Deine Flüge und Reisen an einem Ort. Drei kurze Angaben, dann kann es losgehen.")
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Wie heisst du?") {
                    TextField("Vor- und Nachname", text: $name).textContentType(.name)
                }
                Section {
                    AirportPickerField(title: String(localized: "Stadt, z.B. Zürich"), code: $home)
                } header: {
                    Text("Von wo fliegst du meistens?")
                } footer: {
                    Text("Wird beim Eintragen eines Flugs vorgeschlagen. Du kannst es später ändern.")
                }
                InviteSection()
                Section {
                    Button {
                        Task {
                            await Notifier.requestAuthorization()
                            PushClient.register()
                            asked = true
                        }
                    } label: {
                        Label(asked ? String(localized: "Mitteilungen eingerichtet") : String(localized: "Mitteilungen erlauben"),
                              systemImage: asked ? "checkmark.circle.fill" : "bell.badge")
                    }
                    .disabled(asked)
                } footer: {
                    Text("Damit erinnert dich die App an Check-in, Abflug und offene Dinge vor einer Reise.")
                }
                Section {
                    Button {
                        Task {
                            // whoever skipped the button above is asked now: without it no reminder can be shown
                            if !asked {
                                await Notifier.requestAuthorization()
                                PushClient.register()
                            }
                            UserDefaults.standard.set(true, forKey: "welcomed")
                            dismiss()
                        }
                    } label: {
                        Text("Los geht's").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowBackground(Color.clear)
                }
            }
            .interactiveDismissDisabled()
        }
    }
}

/// Takes flights over from the iPhone calendar without any search service: what the calendar entry says is used.
struct CalendarImportSheet: View {
    @Environment(FlightStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var found: [FlightCandidate] = []
    @State private var selected: Set<String> = []
    @State private var status: String?
    @State private var busy = true
    @State private var importing: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                if busy { HStack { ProgressView(); Text("Kalender wird durchsucht …") } }
                if let status { Text(status).foregroundStyle(.secondary) }
                ForEach(found) { c in
                    Button {
                        if !selected.insert(c.id).inserted { selected.remove(c.id) }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(c.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: "\(c.number) · \(c.airports.prefix(2).joined(separator: " → "))").foregroundStyle(.primary)
                                Text(c.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .disabled(busy)
            .onDisappear { importing?.cancel() }
            .navigationTitle("Aus dem Kalender")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { importing?.cancel(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") {
                        busy = true
                        importing = Task { await importSelected() }
                    }.disabled(selected.isEmpty || busy)
                }
            }
            .task {
                do {
                    found = try await CalendarImport.scan().filter { !$0.cancelled && $0.airports.count >= 2 && !store.contains(number: $0.number, date: $0.date) }
                        .sorted { $0.date > $1.date }
                    selected = Set(found.filter { $0.date > Date().addingTimeInterval(-86400) }.map(\.id))
                    if found.isEmpty { status = String(localized: "Keine neuen Flüge im Kalender gefunden.") }
                } catch {
                    status = error.localizedDescription
                }
                busy = false
            }
        }
    }

    private func importSelected() async {
        defer { busy = false }
        var ready: [Flight] = []
        var imported = Set<String>()
        for c in found where selected.contains(c.id) {
            guard !Task.isCancelled else { return }
            if let flight = await ImportView.manualFlight(c, trusted: true) {
                ready.append(flight)
                imported.insert(c.id)
            }
        }
        guard !Task.isCancelled else { return }
        if !ready.isEmpty {
            guard let plan = store.prepareImport(ready, replacing: false), store.commitImport(plan) else {
                status = String(localized: "Import nicht gespeichert. Bitte prüfe die Auswahl und versuche es erneut.")
                return
            }
        }
        selected.subtract(imported)
        if selected.isEmpty { dismiss(); return }
        found.removeAll { imported.contains($0.id) }
        status = String(localized: "Der Kalenderimport hat \(ready.count) Flüge übernommen und \(selected.count) unvollständige Einträge übersprungen.")
    }
}
