import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ImportView: View {
    var initialFile: URL? = nil

    @Environment(FlightStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var candidates: [FlightCandidate] = []
    @State private var selected: Set<String> = []
    @State private var status: String?
    @State private var activeJobs = 0
    private var busy: Bool { activeJobs > 0 }
    @State private var importTask: Task<Void, Never>?
    @State private var processedAfterSave: [String] = []
    @State private var prepared: PreparedImport?
    @State private var confirmReplacement = false

    @State private var pasteText = ""
    @State private var picking = false
    @State private var connected = OutlookAuth.shared.isConnected
    @State private var pendingMails: [OutlookMail.MailItem] = []
    @State private var replaceExisting = false
    @State private var wipeOnImport = false

    private struct PreparedImport {
        let plan: FlightStore.ImportPlan
        let live: Int
        let manual: Int
        let skipped: Int
    }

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
                                guard OutlookAuth.shared.signOut() else {
                                    status = PersistenceFailure.keychainMessage
                                    return
                                }
                                pendingMails = []
                                processedAfterSave = []
                                wipeOnImport = false
                                replaceExisting = false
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
                        Toggle("Flüge nach Prüfung ersetzen", isOn: $replaceExisting)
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
                            importTask = Task { await importSelected() }
                        } label: {
                            Text("\(selected.count) Flüge importieren").frame(maxWidth: .infinity).fontWeight(.semibold)
                        }
                        .disabled(selected.isEmpty || busy)
                    } footer: {
                        Text("Live-Daten werden nur für Flüge der nächsten 3 Tage abgefragt, alle anderen kommen aus den Mail-Angaben.")
                    }
                }
            }
            .disabled(busy)
            .navigationTitle("Aus E-Mails importieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") {
                        importTask?.cancel()
                        dismiss()
                    }
                }
            }
            .onDisappear { importTask?.cancel() }
            .alert("Flugliste ersetzen?", isPresented: $confirmReplacement, presenting: prepared) { result in
                Button("Abbrechen", role: .cancel) {
                    prepared = nil
                    status = String(localized: "Deine bisherigen Flüge bleiben erhalten.")
                }
                Button("Ersetzen", role: .destructive) { finish(result) }
            } message: { result in
                Text("Die neue Liste enthält \(result.plan.count) Flüge. Übersprungen wurden \(result.skipped) Treffer. \(result.plan.removedCount) bisherige Flüge samt Dokumenten und Freigaben werden gelöscht.")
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
        // Replacement belongs only to the mail run for which it was selected.
        if !ignoreStored { wipeOnImport = false }
        for c in found where !c.cancelled && !candidates.contains(where: { $0.id == c.id }) {
            candidates.append(c)
            if (ignoreStored || !store.contains(number: c.number, date: c.date)) && Self.isPlausible(c) { selected.insert(c.id) }
        }
        candidates.sort { $0.date > $1.date }
    }

    private func scanCalendar() async {
        activeJobs += 1
        defer { activeJobs -= 1 }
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
        activeJobs += 1
        defer { activeJobs -= 1 }
        let document = OutlookMail.MailItem(id: "file-" + source, subject: source, from: "", received: Date(), text: String(text.prefix(20_000)))
        let result: MailAI.ExtractResult
        do {
            result = try await MailAI.extractAll([document], progress: { _ in })
        } catch {
            status = error.localizedDescription
            return
        }
        merge(result.flights)
        guard let stays = saveBookings(result) else { return }
        if stays > 0 { status = (status ?? "") + String(localized: " \(stays) Hotels/Mietwagen/Züge wurden direkt den Reisen hinzugefügt.") }
    }

    private func scanOutlook() async {
        activeJobs += 1
        // Keep the screen awake and ask iOS for extra time if the app goes to the background
        UIApplication.shared.isIdleTimerDisabled = true
        let bgTask = UIApplication.shared.beginBackgroundTask(withName: "MailScan")
        defer {
            activeJobs -= 1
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
        activeJobs += 1
        wipeOnImport = false
        UIApplication.shared.isIdleTimerDisabled = true
        let bgTask = UIApplication.shared.beginBackgroundTask(withName: "MailAI")
        defer {
            activeJobs -= 1
            UIApplication.shared.isIdleTimerDisabled = false
            UIApplication.shared.endBackgroundTask(bgTask)
        }
        do {
            let result = try await MailAI.extractAll(pendingMails) { message in status = message }
            // Failed analyses may leave gaps. In that case only offer an additive import.
            wipeOnImport = replaceExisting && !result.flights.isEmpty && result.failedMails == 0
            processedAfterSave = []
            candidates = []
            selected = []
            merge(result.flights, ignoreStored: wipeOnImport)
            guard let stays = saveBookings(result) else {
                wipeOnImport = false
                return
            }
            let failed = Set(result.failedIDs)
            processedAfterSave = pendingMails.map(\.id).filter { !failed.contains($0) }
            pendingMails = []
            if candidates.isEmpty { rememberProcessed() }
            var text = String(localized: "\(result.flights.count) Flüge erkannt – prüfen und importieren.")
            if stays > 0 { text += String(localized: " \(stays) Hotels/Mietwagen/Züge wurden direkt den Reisen hinzugefügt.") }
            if result.failedMails > 0 {
                let why = result.failure ?? String(localized: "KI-Fehler")
                text += String(localized: " Achtung: \(result.failedMails) Mails konnten nicht gelesen werden (\(why)) – später nochmal scannen.")
                if replaceExisting { text += String(localized: " Deine bisherigen Flüge bleiben deshalb erhalten.") }
            }
            replaceExisting = false
            status = text
        } catch {
            status = error.localizedDescription
        }
    }

    private func saveBookings(_ result: MailAI.ExtractResult) -> Int? {
        var stays = 0
        for b in result.bookings {
            let prior = PersistenceFailure.count
            if BookingStore.shared.upsert(b, moved: result.moved[b.id]) && !b.cancelled { stays += 1 }
            guard PersistenceFailure.count == prior else {
                status = PersistenceFailure.saveMessage
                return nil
            }
        }
        return stays
    }

    /// Never suppress future checks for a failed analysis or for a batch that was abandoned before saving.
    private func rememberProcessed() {
        guard !processedAfterSave.isEmpty else { return }
        let ids = Set(processedAfterSave)
        let previous = UserDefaults.standard.stringArray(forKey: "processedMailIDs") ?? []
        let ordered = previous.filter { !ids.contains($0) } + processedAfterSave
        UserDefaults.standard.set(Array(ordered.suffix(500)), forKey: "processedMailIDs")
        processedAfterSave = []
    }

    private func importSelected() async {
        activeJobs += 1
        defer { activeJobs -= 1; importTask = nil }
        let todo = candidates.filter { selected.contains($0.id) }
        let replacing = wipeOnImport
        var incoming: [Flight] = []
        var live = 0
        for (i, c) in todo.enumerated() {
            guard !Task.isCancelled else { return }
            status = String(localized: "Importiere \(i + 1)/\(todo.count): \(c.number) …")
            if abs(c.date.timeIntervalSinceNow) < 3 * 86400, FlightData.isConfigured,
               let results = try? await FlightData.search(number: c.number, date: c.date),
               var pick = Self.match(c, in: results),
               (!replacing || (pick.departure.coordinate != nil && pick.arrival.coordinate != nil)) {
                if let ref = c.bookingReference?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !ref.isEmpty {
                    pick.bookingReference = ref
                }
                incoming.append(pick)
                live += 1
            } else if !Task.isCancelled, let manual = await Self.manualFlight(c) {
                incoming.append(manual)
            }
        }
        guard !Task.isCancelled else { return }
        guard let plan = store.prepareImport(incoming, replacing: replacing) else {
            status = String(localized: "Keine Flüge übernommen. Deine bisherigen Flüge bleiben erhalten.")
            return
        }
        let result = PreparedImport(plan: plan, live: live, manual: incoming.count - live, skipped: todo.count - incoming.count)
        if replacing {
            prepared = result
            confirmReplacement = true
        } else {
            finish(result)
        }
    }

    private func finish(_ result: PreparedImport) {
        prepared = nil
        guard store.commitImport(result.plan) else {
            status = String(localized: "Import nicht gespeichert. Bitte prüfe die Auswahl und versuche es erneut.")
            return
        }
        wipeOnImport = false
        selected = []
        if result.skipped == 0 { rememberProcessed() }
        status = String(localized: "\(result.live) Flüge mit Live-Daten")
            + (result.manual > 0 ? String(localized: ", \(result.manual) aus den Mail-Angaben importiert") : "")
            + (result.skipped > 0 ? String(localized: ", \(result.skipped) unplausible Treffer verworfen") : "") + "."
    }

    /// A through flight can have multiple legs under one number. Only a matching route may carry a booking code.
    static func match(_ candidate: FlightCandidate, in flights: [Flight]) -> Flight? {
        if let from = candidate.airports.first, let to = candidate.airports.dropFirst().first {
            if let exact = flights.first(where: { $0.departure.code == from && $0.arrival.code == to }) { return exact }
        }
        if candidate.aiVerified || candidate.bookingReference != nil { return nil }
        return flights.first(where: { $0.departure.code == candidate.airports.first }) ?? flights.first
    }

    /// Known airline and two airport codes, or a verified result with two airport codes.
    static func isPlausible(_ c: FlightCandidate) -> Bool {
        if c.aiVerified { return c.airports.count == 2 }
        let code = String(c.number.prefix(2))
        return FlightTextParser.airlines.contains(code) && c.airports.count == 2
    }

    /// Flight built from the mail data (old flights the APIs no longer know, or future flights not yet in their range).
    /// `trusted`: the source is reliable by itself (an entry in the user's own calendar), so an upcoming flight is
    /// taken over without the AI or a flight data service having confirmed it.
    /// `forReview`: only stage a suggestion. No automatic import of an unverified future flight.
    static func manualFlight(_ c: FlightCandidate, trusted: Bool = false, forReview: Bool = false) async -> Flight? {
        guard isPlausible(c), trusted || forReview || c.aiVerified || c.date < Date().addingTimeInterval(-86400),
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
        if let ref = c.bookingReference?.trimmingCharacters(in: .whitespacesAndNewlines), !ref.isEmpty {
            f.bookingReference = ref.uppercased()
        }
        return f
    }

    private static func localDate(_ day: Date, time: String?, tz: TimeZone, dayOffset: Int) -> Date? {
        guard let time, time.count >= 4 else { return nil }
        let parts = time.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) ?? -1 }
        guard parts.count >= 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]), (-1...2).contains(dayOffset) else { return nil }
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
