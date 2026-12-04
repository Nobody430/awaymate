import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ImportView: View {
    var initialFile: URL? = nil

    @Environment(FlightStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("outlookClientID") private var clientID = ""

    @State private var candidates: [FlightCandidate] = []
    @State private var selected: Set<String> = []
    @State private var status: String?
    @State private var busy = false
    @State private var pasteText = ""
    @State private var picking = false
    @State private var connected = OutlookAuth.shared.isConnected
    @State private var pendingMails: [OutlookMail.MailItem] = []
    @State private var replaceExisting = false
    @State private var wipeOnImport = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if OutlookAuth.shared.clientID.isEmpty {
                        Text("Zuerst unter Einstellungen → E-Mail-Import die Outlook-Client-ID eintragen.")
                            .foregroundStyle(.secondary)
                    } else {
                        Button {
                            Task { await scanOutlook() }
                        } label: {
                            Label(connected ? String(localized: "Postfach nach Flügen durchsuchen") : String(localized: "Mit Outlook anmelden & durchsuchen"),
                                  systemImage: "envelope.badge")
                        }
                        .disabled(busy)
                        if connected {
                            Button("Outlook abmelden", role: .destructive) {
                                OutlookAuth.shared.signOut()
                                connected = false
                            }
                        }
                    }
                } header: {
                    Text("Outlook / Hotmail / MSN")
                } footer: {
                    Text(AIClient.hasKey
                         ? String(localized: "Mit KI-Erkennung: Die KI liest die gefundenen Mails und übernimmt nur echte Buchungen (inkl. Umbuchungen und Stornos).") + " " + String(localized: "Mit KI-Key gehen Reise-Mails mit Betreff und Text an deinen gewählten KI-Anbieter (Anthropic oder OpenAI) – auch darin stehende Türcodes und Buchungscodes.")
                         : String(localized: "Tipp: Mit einem KI-Key (Einstellungen → KI-Erkennung) werden Flüge viel genauer erkannt."))
                }

                if !pendingMails.isEmpty {
                    Section {
                        Text("\(pendingMails.count) Reise-Mails gefunden.")
                        Toggle("Bisherige Flüge vorher löschen (sauberer Neuimport)", isOn: $replaceExisting)
                        if replaceExisting {
                            Text("Gelöscht werden nur Flüge, und erst wenn du die neuen importierst. Unterkünfte und andere Buchungen bleiben.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Button {
                            Task { await runAI() }
                        } label: {
                            Label("KI-Analyse starten (ca. \(max(0.05, MailAI.estimatedCost(pendingMails)).formatted(.currency(code: "USD").precision(.fractionLength(2)))))", systemImage: "sparkles")
                                .fontWeight(.semibold)
                        }
                        .disabled(busy)
                    } footer: {
                        Text(AIClient.provider == .openai
                             ? String(localized: "Kosten werden direkt von deinem OpenAI-Guthaben abgebucht. Die Mail-Texte gehen dafür verschlüsselt an OpenAI.")
                             : String(localized: "Kosten werden direkt von deinem Claude-Guthaben abgebucht. Die Mail-Texte gehen dafür verschlüsselt an Anthropic."))
                    }
                }

                Section {
                    Button {
                        Task { await scanCalendar() }
                    } label: {
                        Label("Kalender nach Flügen durchsuchen", systemImage: "calendar.badge.plus")
                    }
                    .disabled(busy)
                } header: {
                    Text("Kalender")
                } footer: {
                    Text("Findet Einträge mit Flugnummer (z.B. von der Airline oder vom Reisebüro) der letzten zwei Jahre und des nächsten Jahres. Mit zwei Flughafen-Codes im Eintrag werden Zeiten und Strecke direkt übernommen.")
                }

                Section("Mail-Text einfügen") {
                    TextEditor(text: $pasteText)
                        .frame(minHeight: 110)
                        .font(.footnote)
                    HStack {
                        Button("Aus Zwischenablage") {
                            pasteText = UIPasteboard.general.string ?? ""
                            analyze(pasteText, source: String(localized: "Eingefügter Text"))
                        }
                        .buttonStyle(.borderless)
                        Spacer()
                        Button("Analysieren") { analyze(pasteText, source: String(localized: "Eingefügter Text")) }
                            .buttonStyle(.borderless)
                            .disabled(pasteText.isEmpty)
                    }
                }

                Section {
                    Button { picking = true } label: {
                        Label("PDF / E-Mail-Datei wählen", systemImage: "doc.text.magnifyingglass")
                    }
                } footer: {
                    Text("Tipp: In Outlook ein PDF-Ticket oder eine Bordkarte teilen → „Awaymate“ wählen.")
                    if AIClient.hasKey {
                        Text("Mit KI-Key geht der Text der Datei an deinen gewählten KI-Anbieter – auch darin stehende Türcodes und Buchungscodes.")
                    }
                }

                if let status {
                    Section {
                        HStack {
                            if busy { ProgressView().padding(.trailing, 6) }
                            Text(status).font(.subheadline)
                        }
                    }
                }

                if !candidates.isEmpty {
                    Section {
                        ForEach(candidates) { c in
                            let exists = store.contains(number: c.number, date: c.date)
                            Toggle(isOn: Binding(
                                get: { selected.contains(c.id) },
                                set: { on in if on { selected.insert(c.id) } else { selected.remove(c.id) } }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(c.number) · \(Fmt.day(c.date))").font(.headline)
                                    if !c.airports.isEmpty {
                                        Text(c.airports.joined(separator: " → ")).font(.subheadline)
                                    }
                                    Text(exists ? String(localized: "Bereits gespeichert") : c.source)
                                        .font(.caption)
                                        .foregroundStyle(exists ? .orange : .secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        HStack {
                            Button("Alle") { selected = Set(candidates.map(\.id)) }.buttonStyle(.borderless)
                            Spacer()
                            Button("Keine") { selected = [] }.buttonStyle(.borderless)
                        }
                    } header: {
                        Text("Gefundene Flüge (\(candidates.count))")
                    } footer: {
                        Text("Schalter aus = nicht geflogen bzw. nicht importieren.")
                    }
                    Section {
                        Button {
                            Task { await importSelected() }
                        } label: {
                            Text("\(selected.count) Flüge importieren").frame(maxWidth: .infinity).fontWeight(.semibold)
                        }
                        .disabled(selected.isEmpty || busy)
                    } footer: {
                        Text("Live-Daten werden nur für Flüge der nächsten 3 Tage abgefragt, alle anderen kommen aus den Mail-Angaben.")
                    }
                }
            }
            .navigationTitle("Aus E-Mails importieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } }
            }
            .fileImporter(isPresented: $picking,
                          allowedContentTypes: [.pdf, .emailMessage, .plainText, .html, .text],
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { urls.forEach(analyzeFile) }
            }
            .task {
                if let initialFile { analyzeFile(initialFile) }
            }
        }
    }

    // MARK: Actions

    private func merge(_ found: [FlightCandidate], ignoreStored: Bool = false) {
        // "delete the stored flights first" belongs to the mail run it was chosen for, not to what a file, a pasted
        // text or the calendar adds afterwards
        if !ignoreStored { wipeOnImport = false }
        for c in found where !c.cancelled && !candidates.contains(where: { $0.id == c.id }) {
            candidates.append(c)
            if (ignoreStored || !store.contains(number: c.number, date: c.date)) && Self.isPlausible(c) { selected.insert(c.id) }
        }
        candidates.sort { $0.date > $1.date }
    }

    private func scanCalendar() async {
        busy = true
        defer { busy = false }
        do {
            let found = try await CalendarImport.scan()
            merge(found)
            status = found.isEmpty ? String(localized: "Keine Flüge im Kalender gefunden.") : String(localized: "\(found.count) Flug/Flüge im Kalender gefunden – prüfen und importieren.")
        } catch {
            status = error.localizedDescription
        }
    }

    private func analyze(_ text: String, source: String) {
        let found = FlightTextParser.parse(text, source: source)
        merge(found)
        status = found.isEmpty ? String(localized: "Keine Flüge erkannt.") : String(localized: "\(found.count) Flug/Flüge erkannt.")
    }

    private func analyzeFile(_ url: URL) {
        guard let text = DocumentText.extract(from: url), !text.isEmpty else {
            status = String(localized: "Datei konnte nicht gelesen werden: \(url.lastPathComponent)")
            return
        }
        analyze(text, source: url.lastPathComponent)
        // With an AI key the document is also read for hotels, rental cars and trains (and flights the pattern search missed)
        if AIClient.hasKey { Task { await analyzeWithAI(text, source: url.lastPathComponent) } }
    }

    private func analyzeWithAI(_ text: String, source: String) async {
        busy = true
        defer { busy = false }
        let document = OutlookMail.MailItem(id: "file-" + source, subject: source, from: "", received: Date(), text: String(text.prefix(20_000)))
        guard let result = try? await MailAI.extractAll([document], progress: { _ in }) else { return }
        merge(result.flights)
        var stays = 0
        for b in result.bookings where BookingStore.shared.upsert(b, moved: result.moved.contains(b.id)) && !b.cancelled { stays += 1 }
        if stays > 0 { status = (status ?? "") + String(localized: " \(stays) Hotels/Mietwagen/Züge wurden direkt den Reisen hinzugefügt.") }
    }

    private func scanOutlook() async {
        busy = true
        // Keep the screen awake and ask iOS for extra time if the app goes to the background
        UIApplication.shared.isIdleTimerDisabled = true
        let bgTask = UIApplication.shared.beginBackgroundTask(withName: "MailScan")
        defer {
            busy = false
            UIApplication.shared.isIdleTimerDisabled = false
            UIApplication.shared.endBackgroundTask(bgTask)
        }
        do {
            if !OutlookAuth.shared.isConnected {
                status = String(localized: "Anmeldung …")
                try await OutlookAuth.shared.signIn()
                connected = true
            }
            if AIClient.hasKey {
                let mails = try await OutlookMail.fetchMails { message in status = message }
                pendingMails = MailAI.relevant(mails)
                status = String(localized: "\(mails.count) Mails durchsucht, \(pendingMails.count) davon enthalten Flugdaten.")
            } else {
                let found = try await OutlookMail.scan { message in status = message }
                merge(found)
            }
        } catch {
            status = error.localizedDescription
            connected = OutlookAuth.shared.isConnected
        }
    }

    private func runAI() async {
        busy = true
        UIApplication.shared.isIdleTimerDisabled = true
        let bgTask = UIApplication.shared.beginBackgroundTask(withName: "MailAI")
        defer {
            busy = false
            UIApplication.shared.isIdleTimerDisabled = false
            UIApplication.shared.endBackgroundTask(bgTask)
        }
        do {
            let result = try await MailAI.extractAll(pendingMails) { message in status = message }
            // The stored flights are only deleted when the new ones are really imported (importSelected):
            // closing this sheet in between must not leave an empty app.
            // … and never after a run in which mails could not be read: what comes back then is only a part, and
            // the stored flights must not be given up for a part.
            wipeOnImport = replaceExisting && !result.flights.isEmpty && result.failedMails == 0
            // these mails were read and paid for: the automatic check does not send them again
            let ordered = (UserDefaults.standard.stringArray(forKey: "processedMailIDs") ?? []) + pendingMails.map(\.id)
            UserDefaults.standard.set(Array(ordered.suffix(500)), forKey: "processedMailIDs")
            pendingMails = []
            candidates = []
            selected = []
            merge(result.flights, ignoreStored: wipeOnImport)
            // "start over" is about flights only: stays (with their door codes) are merged, never wiped by an import
            var stays = 0
            for b in result.bookings where BookingStore.shared.upsert(b, moved: result.moved.contains(b.id)) && !b.cancelled { stays += 1 }
            var text = String(localized: "\(result.flights.count) Flüge erkannt – prüfen und importieren.")
            if stays > 0 { text += String(localized: " \(stays) Hotels/Mietwagen/Züge wurden direkt den Reisen hinzugefügt.") }
            if result.failedMails > 0 {
                let why = result.failure ?? String(localized: "KI-Fehler")
                text += String(localized: " Achtung: \(result.failedMails) Mails konnten nicht gelesen werden (\(why)) – später nochmal scannen.")
                if replaceExisting { text += String(localized: " Deine bisherigen Flüge bleiben deshalb erhalten.") }
            }
            status = text
        } catch {
            status = error.localizedDescription
        }
    }

    private func importSelected() async {
        busy = true
        defer { busy = false }
        let todo = candidates.filter { selected.contains($0.id) }
        var replaced: [Flight] = []
        if wipeOnImport, !todo.isEmpty {
            replaced = store.flights
            store.deleteAll(dismiss: false)
            wipeOnImport = false
        }
        var ok = 0, fallback = 0, skipped = 0
        for (i, c) in todo.enumerated() {
            status = String(localized: "Importiere \(i + 1)/\(todo.count): \(c.number) …")
            do {
                // Save the API quota: only flights around today get live data; everything else from the mail.
                let near = abs(c.date.timeIntervalSinceNow) < 3 * 86400
                guard near, FlightData.isConfigured else { throw APIError.notFound }
                let results = try await FlightData.search(number: c.number, date: c.date)
                guard var pick = results.first(where: { c.airports.contains($0.departure.code) }) ?? results.first else { throw APIError.notFound }
                // the live record cannot know the booking code – the mail does. Without it a later cancellation
                // mail for this very booking could not be matched to the flight.
                if let ref = c.bookingReference?.trimmingCharacters(in: .whitespaces).uppercased(), !ref.isEmpty {
                    pick.bookingReference = ref
                    if pick.notes.isEmpty { pick.notes = String(localized: "Buchungscode: \(ref)") }
                }
                store.add(pick)
                ok += 1
            } catch {
                // Not confirmed by the flight data service: only keep plausible past flights with real airports
                if let manual = await Self.manualFlight(c) {
                    store.add(manual)
                    fallback += 1
                } else {
                    skipped += 1
                }
            }
            selected.remove(c.id)
        }
        // "start over": a boarding pass or scan kept for a flight follows it to its new entry; what belonged to a
        // flight that was not read in again goes with that flight
        for old in replaced {
            if let now = store.flights.first(where: { FlightStore.isSameFlight($0, old) }) {
                FlightDocs.move(from: old.id, to: now.id)
            } else {
                FlightDocs.removeAll(for: old.id)
            }
        }
        status = String(localized: "\(ok) Flüge mit Live-Daten")
            + (fallback > 0 ? String(localized: ", \(fallback) aus den Mail-Angaben importiert") : "")
            + (skipped > 0 ? String(localized: ", \(skipped) unplausible Treffer verworfen") : "") + "."
    }

    /// Known airline, two airport codes, in the past.
    static func isPlausible(_ c: FlightCandidate) -> Bool {
        if c.aiVerified { return c.airports.count == 2 }
        let code = String(c.number.prefix(2))
        return FlightTextParser.airlines.contains(code) && c.airports.count == 2
    }

    /// Flight built from the mail data (old flights the APIs no longer know, or future flights not yet in their range).
    /// `trusted`: the source is reliable by itself (an entry in the user's own calendar), so an upcoming flight is
    /// taken over without the AI or a flight data service having confirmed it.
    static func manualFlight(_ c: FlightCandidate, trusted: Bool = false) async -> Flight? {
        guard isPlausible(c), trusted || c.aiVerified || c.date < Date().addingTimeInterval(-86400),
              let depCode = c.airports.first, let arrCode = c.airports.dropFirst().first, depCode != arrCode else { return nil }
        var dep = await AirportLookup.fill(FlightEndpoint(iata: depCode), code: depCode)
        var arr = await AirportLookup.fill(FlightEndpoint(iata: arrCode), code: arrCode)
        // Both airports must really exist
        guard dep.coordinate != nil, arr.coordinate != nil else { return nil }
        dep.scheduled = localDate(c.date, time: c.departureTime, tz: dep.tz, dayOffset: 0)
        arr.scheduled = localDate(c.date, time: c.arrivalTime, tz: arr.tz, dayOffset: c.arrivalDayOffset)
        let future = (dep.scheduled ?? c.date) > Date()
        var f = Flight(number: c.number, date: Fmt.apiDate.string(from: c.date), status: future ? "Expected" : "Arrived",
                       departure: dep, arrival: arr)
        if let ref = c.bookingReference {
            f.notes = String(localized: "Buchungscode: \(ref)")
            f.bookingReference = ref.uppercased()
        }
        return f
    }

    private static func localDate(_ day: Date, time: String?, tz: TimeZone, dayOffset: Int) -> Date? {
        guard let time, time.count >= 4 else { return nil }
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        // Gregorian numbers for a Gregorian date – the phone's own calendar may count years differently
        var here = Calendar(identifier: .gregorian)
        here.timeZone = .current
        let local = here.dateComponents([.year, .month, .day], from: day)
        var comps = DateComponents(year: local.year, month: local.month, day: local.day, hour: parts[0], minute: parts[1])
        comps.timeZone = tz
        guard let d = cal.date(from: comps) else { return nil }
        return cal.date(byAdding: .day, value: dayOffset, to: d)
    }
}
