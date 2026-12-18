import SwiftUI
import UniformTypeIdentifiers

/// Keep partial edits out of live credentials, including while the app enters the background.
struct PushServerDraft: Equatable {
    var address: String
    var token: String

    @MainActor var isValid: Bool {
        address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || PushClient.endpoint("/sync", server: address) != nil
    }

    @MainActor func commit(writeToken: (String) -> Bool, writeAddress: (String) -> Void) -> Bool {
        guard isValid, writeToken(token.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        writeAddress(address.trimmingCharacters(in: .whitespacesAndNewlines))
        return true
    }
}

struct SettingsView: View {
    @Environment(FlightStore.self) private var store
    @Secret("apiKey") private var apiKey = ""
    @AppStorage("provider") private var provider = FlightProvider.aerodatabox.rawValue
    @Secret("flightawareKey") private var flightawareKey = ""
    @AppStorage("autoRefresh") private var autoRefresh = true
    @AppStorage("notifyChanges") private var notifyChanges = true
    @AppStorage("reminders") private var reminders = true
    @AppStorage("liveActivities") private var liveActivities = true
    @AppStorage("outlookClientID") private var outlookClientID = ""
    @Secret("anthropicKey") private var anthropicKey = ""
    @Secret("openaiKey") private var openaiKey = ""
    @AppStorage("openaiModel") private var openaiModel = "gpt-5-mini"
    @AppStorage("aiProvider") private var aiProvider = AIClient.Provider.claudeFast.rawValue
    @AppStorage("passengerName") private var passengerName = ""
    @AppStorage("mailWatch") private var mailWatch = true
    @AppStorage("pushServerURL") private var pushServerURL = ""
    @AppStorage("travelMode") private var travelMode = true
    @Secret("pushServerToken") private var pushServerToken = ""
    @State private var pushStatus: String?
    @State private var serverDraft: PushServerDraft?

    private func serverField(_ key: WritableKeyPath<PushServerDraft, String>) -> Binding<String> {
        let saved = PushServerDraft(address: pushServerURL, token: pushServerToken)
        return Binding(get: { (serverDraft ?? saved)[keyPath: key] }, set: { value in
            var draft = serverDraft ?? saved
            draft[keyPath: key] = value
            serverDraft = draft == saved ? nil : draft
        })
    }

    @ViewBuilder private var serverEditor: some View {
        TextField("Server-Adresse (z.B. skylog-push.name.workers.dev)", text: serverField(\.address))
            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
        SecureField("Server-Token", text: serverField(\.token))
            .textInputAutocapitalization(.never).autocorrectionDisabled()
        if let draft = serverDraft {
            if !draft.isValid { Text("Ungültige Adresse.").foregroundStyle(.orange) }
            if PushClient.revokesWaiting { Text(linksStillLive).foregroundStyle(.orange) }
            Button("Sichern") {
                PushClient.bindLegacyRevocations()
                guard draft.commit(writeToken: { Secrets.set($0, for: "pushServerToken") },
                                   writeAddress: { pushServerURL = $0 }) else {
                    message = PersistenceFailure.keychainMessage
                    return
                }
                serverDraft = nil
                pushStatus = nil
                syncStatus = nil
                deviceSyncStatus = nil
                PushClient.lastStatus = nil
                PushClient.dropStaleMove()
            }
            .disabled(!draft.isValid)
            Button("Abbrechen", role: .cancel) { serverDraft = nil }
        }
    }

    @State private var askEndLinks = false
    @AppStorage("mailAutoAdd") private var mailAutoAdd = false
    @AppStorage("homeStation") private var homeStation = ""
    @AppStorage("homeAirport") private var homeAirport = ""
    @AppStorage("homeCurrency") private var homeCurrency = ""
    @AppStorage(Maps.key) private var mapsApp = Maps.app.rawValue
    @AppStorage(AirportBuffer.key) private var airportBuffer = 0

    @State private var importing = false
    @State private var confirmWipe = false
    @State private var message: String?
    @AppStorage("calendarSync") private var calendarSync = false
    @AppStorage("deviceSync") private var deviceSync = false
    @AppStorage("profileSync") private var profileSync = false
    @AppStorage("diagLevel") private var diagLevel = 1
    @State private var confirmClearLog = false
    @AppStorage(AppMode.key) private var nerd = false
    @AppStorage(CodeLock.key) private var accessLock = true
    @State private var syncStatus: String?
    @AppStorage("deviceSyncStatus") private var deviceSyncStatus: String?
    @State private var askClearServer = false
    @State private var diagFile: SharedFile?
    @State private var exportFile: URL?
    @State private var confirmDupes = false
    @State private var confirmJunk = false
    @State private var dupes = 0
    @State private var junk = 0

    /// Links were ended here, but the server has not confirmed it yet (not reached, or it turned the request down).
    private var linksStillLive: String {
        String(localized: "Die geteilten Links laufen noch: Der Server hat das Beenden noch nicht bestätigt. Die App meldet es ihm erneut, sobald sie ihn erreicht.")
    }

    private func linkStatus(_ result: ShareRevocation) -> String {
        let status = PushClient.revokesWaiting ? linksStillLive : String(localized: "\(result.count) Links beendet.")
        return result.savedLocally ? status : status + " " + PersistenceFailure.saveMessage
    }

    private func recount() {
        dupes = store.duplicates.count
        junk = store.incomplete.count
        exportFile = nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if nerd {
                Section {
                    NavigationLink { SetupOverviewView() } label: {
                        Label("Einrichtung Schritt für Schritt", systemImage: "list.number")
                    }
                } footer: {
                    Text("Was du einrichten kannst, was es bringt und was es kostet – in der sinnvollen Reihenfolge.")
                }
                Section {
                    Picker("Datenquelle", selection: $provider) {
                        ForEach(FlightProvider.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    if provider != FlightProvider.aerodatabox.rawValue {
                        SecureField("FlightAware API-Key", text: $flightawareKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        NavigationLink { KeyGuideView(guide: .flightaware) } label: {
                            Label("So bekommst du den FlightAware-Key", systemImage: "questionmark.circle")
                        }
                    }
                    if provider != FlightProvider.flightaware.rawValue {
                        SecureField("RapidAPI-Key (AeroDataBox)", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        NavigationLink { KeyGuideView(guide: .aerodatabox) } label: {
                            Label("So bekommst du den AeroDataBox-Key", systemImage: "questionmark.circle")
                        }
                    }
                    LabeledContent("Abfragen diesen Monat", value: "\(Usage.thisMonth)")
                } header: {
                    Text("Flugdaten")
                } footer: {
                    if provider == FlightProvider.both.rawValue {
                        Text("Kombiniert: Kurzfristige Flüge (±2 Tage) und Live-Status über FlightAware, Flüge weiter in der Zukunft über AeroDataBox. Fällt eine Quelle aus, springt die andere ein. Kurz vor Abflug bzw. nach der Landung ergänzt AeroDataBox fehlendes Gate, Terminal, Check-in-Schalter oder Gepäckband.")
                    } else if provider == FlightProvider.flightaware.rawValue {
                        Text("FlightAware AeroAPI, Stufe „Personal“: monatliches Gratis-Guthaben, danach Abrechnung pro Abfrage (Preis je nach Abfrage). Sehr zuverlässige Zeiten, Gates und Gepäckbänder. Jeder Flughafen wird nur einmal abgefragt und dann gespeichert. Tipp: In FlightAware ein monatliches Ausgabenlimit setzen.")
                    } else {
                        Text("AeroDataBox über RapidAPI: Plan „Basic“ ist gratis (begrenzte Abfragen), grössere Pläne kosten monatlich. Live-Positionen kommen gratis von OpenSky. Flugzeug-Details (Alter) nutzen immer AeroDataBox, falls ein Key hinterlegt ist.")
                    }
                }
                }

                Section {
                    TextField("Dein Name wie auf dem Ticket (z.B. Max Muster)", text: $passengerName)
                        .textContentType(.name)
                    if nerd {
                        NavigationLink { TravelQuizView() } label: {
                            Label("Reiseprofil: 10 Fragen", systemImage: "checklist")
                        }
                    }
                    NavigationLink { ProfileSettingsView() } label: {
                        Label(nerd ? String(localized: "Reisepass & Über mich") : String(localized: "Reisepass"), systemImage: "person.text.rectangle")
                    }
                } header: {
                    Text("Reisender")
                } footer: {
                    if nerd { Text("Beim Mail-Import werden nur Buchungen übernommen, auf denen dieser Name steht. Im Reiseprofil sagst du der App per Text oder Sprache, was du auf Reisen brauchst; daraus entsteht deine Packliste.") }
                }

                Section {
                    // train connections to the airport come from the Swiss timetable: only asked where they can help
                    if DestinationCard.homeCountry == "CH" {
                        TextField("Heimat-Bahnhof / Haltestelle (z.B. Frauenfeld)", text: $homeStation)
                    }
                    HStack {
                        TextField("Heimat-Flughafen (Code, z.B. ZRH)", text: $homeAirport)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .onChange(of: homeAirport) { _, v in
                                let c = String(v.uppercased().filter(\.isLetter).prefix(3))
                                if c != v { homeAirport = c }
                            }
                        if homeAirport.count == 3, let info = AirportLookup.bundledInfo(homeAirport) {
                            Text(info.city ?? info.name ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Picker("Eigene Währung", selection: $homeCurrency) {
                        Text("Automatisch (\(FX.automatic))").tag("")
                        ForEach(FX.choices, id: \.self) { code in
                            Text(verbatim: "\(code) · \(Locale.current.localizedString(forCurrencyCode: code) ?? code)").tag(code)
                        }
                    }
                    Picker("Karten-App", selection: $mapsApp) {
                        ForEach(Maps.App.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Picker("Am Flughafen sein", selection: $airportBuffer) {
                        ForEach(AirportBuffer.choices, id: \.self) { Text(AirportBuffer.label($0)).tag($0) }
                    }
                } header: {
                    Text("Zuhause")
                } footer: {
                    Text("Für Zugverbindungen zum/vom Flughafen und als Vorschlag beim manuellen Eintragen. Unterwegs erkennt Awaymate gebuchte Hotels und zeigt den Weg Flughafen ↔ Hotel.")
                }

                if nerd {
                Section {
                    Picker("KI", selection: $aiProvider) {
                        ForEach(AIClient.Provider.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    if aiProvider == AIClient.Provider.openai.rawValue {
                        SecureField("OpenAI-API-Key (sk-…)", text: $openaiKey)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Modell", text: $openaiModel)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        NavigationLink { KeyGuideView(guide: .openai) } label: {
                            Label("So bekommst du den OpenAI-Key", systemImage: "questionmark.circle")
                        }
                    } else {
                        SecureField("Claude-API-Key (sk-ant-…)", text: $anthropicKey)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        NavigationLink { KeyGuideView(guide: .claude) } label: {
                            Label("So bekommst du den Key", systemImage: "questionmark.circle")
                        }
                    }
                } header: {
                    Text("KI-Erkennung")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Die KI in der App liest nur noch neue Reise-Mails und geteilte PDFs (Flüge, Hotels, Mietwagen, Züge) – das, was von selbst im Hintergrund laufen soll. Jede Mail verbraucht etwas Guthaben bei deinem KI-Anbieter; ohne Reise-Mails kostet es nichts. Reiseplan, Packliste und Profil macht dein Assistent im Chat über den Connector, ohne zusätzliche Kosten.")
                        if aiProvider == AIClient.Provider.openai.rawValue {
                            Text("Wichtig: Ein ChatGPT-Abo (Plus/Pro) gilt nicht für die API. Es braucht API-Guthaben auf platform.openai.com → Billing.")
                        } else {
                            Text("Haiku kostet für einen kompletten Postfach-Import meist nur ein paar Cent. Opus ist genauer, aber etwa 40× teurer.")
                        }
                    }
                }

                Section {
                    Toggle("Neue Mails automatisch prüfen", isOn: $mailWatch)
                    if mailWatch {
                        Toggle("Gefundene Flüge ohne Nachfrage hinzufügen", isOn: $mailAutoAdd)
                    }
                    TextField("Eigene Outlook-Client-ID (nur bei selbst gebauter App)", text: $outlookClientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                    if mailWatch, let e = MailWatcher.lastError {
                        Text("Letzte Mail-Prüfung fehlgeschlagen – \(e)").font(.caption).foregroundStyle(.orange)
                    }
                    NavigationLink {
                        KeyGuideView(guide: .outlook)
                    } label: {
                        Label("So richtest du Outlook ein", systemImage: "questionmark.circle")
                    }
                } header: {
                    Text("E-Mail-Import")
                } footer: {
                    Text("Die Prüfung liest nur neue Mails. Mit KI-Key erkennt sie Flüge, Hotels, Mietwagen und Züge und verbraucht dafür KI-Guthaben; ohne Key erkennt sie nur Flüge und kostet nichts. Sofort prüfen: Briefumschlag-Symbol in der Flug- oder Reiseliste.")
                    if !AIClient.hasKey { Text("Ohne KI schlägt die automatische Mailprüfung erkannte Flüge zur Bestätigung vor, auch wenn automatisches Hinzufügen aktiviert ist.") }
                    if AIClient.hasKey { Text("Mit KI-Key gehen Reise-Mails mit Betreff und Text an deinen gewählten KI-Anbieter (Anthropic oder OpenAI) – auch darin stehende Türcodes und Buchungscodes.") }
                    Text("Einmalig: App registrieren → Kontotyp „Beliebiges Verzeichnis + persönliche Microsoft-Konten“ → Plattform „iOS/macOS“ mit Bundle-ID com.nobody430.skylog → Anwendungs-ID (Client-ID) hier einfügen. Details im README.")
                }

                Section {
                    serverEditor
                    if serverDraft == nil {
                        Button("Verbindung testen") {
                            Task { pushStatus = await PushClient.test() }
                        }
                        .disabled(pushServerURL.isEmpty || pushServerToken.isEmpty)
                        if let s = pushStatus ?? PushClient.lastStatus { Text(s).font(.caption).foregroundStyle(.secondary) }
                        // how notifications reach this phone: straight to Apple, or through the relay once its pass has come
                        switch PushClient.relayState {
                        case "direct": Text("Mitteilungen gehen direkt an Apple.").font(.caption).foregroundStyle(.secondary)
                        case "ready": Text("Mitteilungen über das Relay: Ausweis vorhanden, bereit.").font(.caption).foregroundStyle(.secondary)
                        case "waiting": Text("Mitteilungen über das Relay: Der Ausweis für dieses iPhone ist unterwegs. Lass die App kurz offen; ohne ihn kommen keine Mitteilungen an.").font(.caption).foregroundStyle(.orange)
                        default: EmptyView()
                        }
                        Toggle("Geräte abgleichen (iPhone, iPad)", isOn: Binding(get: { deviceSync }, set: { on in
                            deviceSync = on
                            syncStatus = nil
                            if on { Task { await DeviceSync.sync(.enabled) } }
                        }))
                        .disabled(pushServerURL.isEmpty || pushServerToken.isEmpty)
                        if deviceSync {
                            Toggle("Persönliches Profil mit abgleichen", isOn: Binding(get: { profileSync }, set: { on in
                                profileSync = on
                                DeviceSync.Profile.removePending = !on
                                syncStatus = nil
                                Task { await DeviceSync.sync(.profileChanged) }
                            }))
                            Text("Das Profil mit Gesundheitsangaben und persönlichen Packvorgaben liegt bei Zustimmung lesbar auf deinem Server. Beim Ausschalten wird es beim nächsten Abgleich entfernt. Andere Geräte mit aktiver Freigabe können es erneut hochladen. Persönliche Häkchen und Notizen auf Packlisten bleiben lokal.")
                                .font(.caption).foregroundStyle(.secondary)
                            Button("Jetzt abgleichen") {
                                syncStatus = nil
                                Task { await DeviceSync.sync(.manual) }
                            }
                            if let s = syncStatus ?? deviceSyncStatus { Text(s).font(.caption).foregroundStyle(.secondary) }
                        }
                        if !pushServerURL.isEmpty && !pushServerToken.isEmpty {
                            Button("Kopie auf dem Server löschen", role: .destructive) { askClearServer = true }
                                .confirmationDialog("Kopie auf dem Server löschen", isPresented: $askClearServer, titleVisibility: .visible) {
                                    Button("Nur die Kopie löschen", role: .destructive) {
                                        let target = DeviceSync.destination
                                        Task { syncStatus = await DeviceSync.clearServer(target) }
                                    }
                                    Button("Kopie löschen und alle Links beenden", role: .destructive) {
                                        let target = DeviceSync.destination
                                        let result = PushClient.revokeAllShares()
                                        Task {
                                            await PushClient.sync()
                                            let cleared = await DeviceSync.clearServer(target)
                                            // say it as it is: what became of the copy, and that the pages are still
                                            // up until the server has heard of it
                                            syncStatus = cleared + " " + linkStatus(result)
                                        }
                                    }
                                    Button("Abbrechen", role: .cancel) {}
                                } message: {
                                    Text("Die Kopie deiner Flüge, Reisen und Buchungen auf dem Server wird gelöscht und der Abgleich hier ausgeschaltet. Auf diesem Gerät bleibt alles erhalten. Deine anderen Geräte laden ihre Kopie nicht von selbst wieder hoch, erst wenn du dort den Abgleich bewusst wieder einschaltest. Geteilte Reise- und Flug-Links bleiben aktiv, ausser du beendest sie mit.")
                                }
                            Button("Alle geteilten Links beenden", role: .destructive) { askEndLinks = true }
                                .confirmationDialog("Alle geteilten Links beenden", isPresented: $askEndLinks, titleVisibility: .visible) {
                                    Button("Beenden", role: .destructive) {
                                        let result = PushClient.revokeAllShares()
                                        Task {
                                            await PushClient.sync()
                                            syncStatus = linkStatus(result)
                                        }
                                    }
                                    Button("Abbrechen", role: .cancel) {}
                                } message: {
                                    Text("Alle Reise- und Flug-Links, die du geteilt hast, zeigen danach nichts mehr – auch wenn ein anderes Gerät sie noch kennt. Neue Links kannst du jederzeit wieder teilen.")
                                }
                            if !deviceSync, let s = syncStatus ?? deviceSyncStatus { Text(s).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    NavigationLink { KeyGuideView(guide: .pushServer) } label: {
                        Label("So richtest du den Server ein", systemImage: "questionmark.circle")
                    }
                    NavigationLink { GuestsView() } label: {
                        Label("Familie & Freunde einladen", systemImage: "person.badge.plus")
                    }
                    .disabled(serverDraft != nil || pushServerURL.isEmpty || pushServerToken.isEmpty)
                    NavigationLink { AssistantConnectorView() } label: {
                        Label("Mit Claude oder ChatGPT verbinden", systemImage: "bubble.left.and.text.bubble.right")
                    }
                    .disabled(serverDraft != nil)
                } header: {
                    Text("Echtzeit-Pushs (eigener Server)")
                } footer: {
                    Text("Für Live-Meldungen erhält dein Push-Server die aktiven API-Keys von FlightAware und AeroDataBox über HTTPS. Der Geräteabgleich überträgt Flüge, Reisen und Buchungen ohne Dokumente und API-Keys. Verwende auf allen Geräten dieselbe Adresse und dasselbe Token.")
                    Text("Mit dem Server kannst du ausserdem einen Status-Link pro Flug und einen Live-Link für eine ganze Reise mit Familie & Freunden teilen.")
                }
                }

                Section {
                    if nerd {
                        Toggle("Automatisch aktualisieren", isOn: $autoRefresh)
                        Toggle("Reisemodus (im Hintergrund aktualisieren)", isOn: $travelMode)
                            .onChange(of: travelMode) { _, _ in TravelMode.shared.evaluate(store) }
                        Toggle("Mitteilung bei Gate-/Zeitänderung", isOn: $notifyChanges)
                    }
                    Toggle("Live-Aktivität automatisch (4 h vor Abflug)", isOn: $liveActivities)
                    Toggle("Flüge & Hotels in den Kalender eintragen", isOn: $calendarSync)
                        .onChange(of: calendarSync) { _, on in
                            Task {
                                if on {
                                    if await CalendarSync.requestAccess() {
                                        await CalendarSync.sync(store.flights, bookings: BookingStore.shared.bookings)
                                    } else {
                                        calendarSync = false
                                        message = String(localized: "Kein Zugriff auf den Kalender. Erlaube ihn in den iPhone-Einstellungen → Awaymate → Kalender (Vollzugriff).")
                                    }
                                } else {
                                    CalendarSync.removeAll()
                                }
                            }
                        }
                    if calendarSync { CalendarDestinationPicker() }
                    Toggle("Erinnerungen (Check-in, Boarding, Landung)", isOn: $reminders)
                        .onChange(of: reminders) { _, _ in
                            store.flights.forEach { Notifier.scheduleReminders(for: $0) }
                        }
                } header: {
                    Text("Automatik")
                } footer: {
                    if nerd { Text("Mehr als 24 h vor Abflug alle 12 h, 24–4 h vorher alle 2 h, danach alle 15 Min., ab 75 Min. vor Abflug bis zum Start alle 5 Min. (auch über die geplante Zeit hinaus, damit Verspätungen sofort auftauchen). In der Luft alle 15 Min., kurz vor der Landung alle 5 Min., danach bis zum Gepäckband. Etwa 15–40 kostenpflichtige Abfragen pro Flug. iOS lässt die App im Hintergrund nur selten arbeiten – mit Reisemodus öfter; mit eigenem Server kommen Änderungen sofort als Mitteilung.") }
                }

                if nerd {
                Section("Daten") {
                    // the file is written on tap, not on every redraw of the settings
                    if let exportFile {
                        ShareLink(item: exportFile) { Label("Export teilen …", systemImage: "square.and.arrow.up") }
                    } else {
                        Button { exportFile = store.exportURL() } label: {
                            Label("Flüge exportieren (JSON)", systemImage: "square.and.arrow.up")
                        }
                    }
                    Text("Der JSON-Export zum Teilen enthält Flugdaten ohne Notizen, Sitzplätze, Buchungscodes oder Freigabelinks. Er ist keine vollständige Sicherung.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button { importing = true } label: {
                        Label("Flüge importieren", systemImage: "square.and.arrow.down")
                    }
                    if dupes > 0 {
                        Button(role: .destructive) { confirmDupes = true } label: {
                            Label("Duplikate entfernen (\(dupes))", systemImage: "square.on.square.dashed")
                        }
                    }
                    if junk > 0 {
                        Button(role: .destructive) { confirmJunk = true } label: {
                            Label("Aufräumen: \(junk) unvollständige Flüge löschen", systemImage: "wand.and.stars")
                        }
                    }
                    Picker(selection: $diagLevel) {
                        ForEach(DiagLog.Level.allCases) { Text($0.label).tag($0.rawValue) }
                    } label: {
                        Label("Diagnose-Protokoll", systemImage: "list.bullet.rectangle")
                    }
                    Button {
                        if let url = DiagLog.exportURL(flights: store.flights) { diagFile = SharedFile(url: url) }
                    } label: {
                        Label("Diagnose-Protokoll teilen", systemImage: "stethoscope")
                    }
                    Button(role: .destructive) { confirmClearLog = true } label: { Label("Protokoll leeren", systemImage: "eraser") }
                        .confirmationDialog("Diagnose-Protokoll leeren?", isPresented: $confirmClearLog, titleVisibility: .visible) {
                            Button("Protokoll leeren", role: .destructive) { DiagLog.clear() }
                            Button("Abbrechen", role: .cancel) {}
                        } message: {
                            Text("Alle bisherigen Einträge werden gelöscht, auch Hinweise auf frühere Abstürze. Das lässt sich nicht rückgängig machen.")
                        }
                    Button(role: .destructive) { confirmWipe = true } label: {
                        Label("Alle Flüge löschen", systemImage: "trash")
                    }
                }
                }

                Section {
                    NavigationLink { IMAPSetupView() } label: {
                        HStack {
                            Label("Postfach verbinden", systemImage: "envelope")
                            Spacer()
                            if IMAPAccount.isConnected { Text(IMAPAccount.user).foregroundStyle(.secondary).lineLimit(1) }
                        }
                    }
                } header: {
                    Text("E-Mail")
                } footer: {
                    Text("Mit Adresse und Passwort (Gmail, iCloud, GMX, Bluewin, Yahoo …). Die App findet dann neue Flüge in deinen Mails von selbst.")
                }
                Section {
                    // switching it off asks for Face ID first; switching it on never needs to
                    Toggle("Türcodes mit Face ID schützen", isOn: Binding(get: { accessLock }, set: { on in
                        if on { accessLock = true; return }
                        Task {
                            if await CodeLock.shared.confirmOwner(String(localized: "Schutz der Türcodes ausschalten")) { accessLock = false }
                        }
                    }))
                } footer: {
                    Text("Ein: Zugangscodes deiner Unterkünfte erscheinen erst nach Face ID oder dem Code des iPhones und bleiben danach fünf Minuten sichtbar.")
                }
                if !nerd || Invite.active { InviteSection() }

                Section {
                    Toggle("Nerd-Modus", isOn: $nerd)
                } footer: {
                    Text(nerd ? String(localized: "Aus: Die App zeigt nur, was ohne Einrichtung funktioniert. Deine eingetragenen Schlüssel bleiben gespeichert.")
                         : String(localized: "Für alle, die es genau wollen: eigene Zugangsschlüssel für Live-Flugdaten, Mail-Import mit KI, eigener Server und mehr. Jeder Schritt ist in der App erklärt."))
                }

                Section {
                    LabeledContent("Gespeicherte Flüge", value: "\(store.flights.count)")
                    LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "–"))")
                } footer: {
                    Text("Awaymate – Flug- und Reise-App. Daten: FlightAware, AeroDataBox, OpenSky Network, adsb.lol, airplanes.live.")
                }
            }
            .navigationTitle("Einstellungen")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    do {
                        let n = try store.importFlights(from: url)
                        message = String(localized: "\(n) Flüge importiert.")
                    } catch {
                        message = String(localized: "Import fehlgeschlagen: \(error.localizedDescription)")
                    }
                case .failure(let error):
                    message = error.localizedDescription
                }
            }
            .confirmationDialog("Wirklich alle Flüge löschen?", isPresented: $confirmWipe, titleVisibility: .visible) {
                Button("Alle löschen", role: .destructive) { store.deleteAll(); recount() }
            }
            .confirmationDialog("\(dupes) doppelte Flüge entfernen?", isPresented: $confirmDupes, titleVisibility: .visible) {
                Button("Entfernen", role: .destructive) {
                    message = String(localized: "\(store.removeDuplicates()) doppelte Flüge entfernt.")
                    recount()
                }
            } message: {
                Text("Von jedem doppelten Flug bleibt der Eintrag mit den besten Daten.")
            }
            .confirmationDialog("\(junk) unvollständige Flüge löschen?", isPresented: $confirmJunk, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    message = String(localized: "\(store.removeIncomplete()) unvollständige Flüge entfernt.")
                    recount()
                }
            } message: {
                Text(store.incomplete.prefix(8).map { "\($0.number) \($0.departure.code)→\($0.arrival.code) \($0.date)" }.joined(separator: "\n"))
            }
            .onAppear { recount() }
            .sheet(item: $diagFile) { file in
                ShareSheet(items: [file.url]).presentationDetents([.medium, .large])
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}
