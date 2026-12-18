import SwiftUI
import BackgroundTasks
import UserNotifications

@main
struct SkylogApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = FlightStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // after a reinstall: keys and settings come back from the keychain before anything reads them
        SettingsBackup.restoreIfNeeded()
        Secrets.migrate()
        PushClient.dropStaleMove()
        // decided now, before anything can be typed into the profile (see Profile.removePending)
        _ = DeviceSync.Profile.removePending
        DiagLog.start()
        AppMode.decide(hasFlights: !FlightStore.shared.flights.isEmpty)
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        NotificationDelegate.registerCategories()
        // iOS may start the app in the background before the phone was unlocked for the first time. The stored
        // flights, trips and bookings cannot be read then; they are read as soon as iOS says they can be.
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in
                StoreLock.retry()
                SettingsBackup.restoreIfNeeded()
                Secrets.migrate()
                TravelMode.shared.evaluate(FlightStore.shared)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .task {
                    SettingsBackup.save()
                    // a new user is asked on the welcome page, with a sentence that says what for
                    if AppMode.welcomed {
                        await Notifier.requestAuthorization()
                        PushClient.register()
                    }
                    LiveFlight.observeExistingTokens()
                    TravelMode.shared.evaluate(store)
                    BackgroundRefresh.schedule()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .inactive:
                CodeLock.shared.lockOnLeave()
            case .background:
                DiagLog.front(false)
                CodeLock.shared.lock()
                BackgroundRefresh.schedule()
                SettingsBackup.save()
                Task { await DeviceSync.sync() }
            case .active:
                DiagLog.front(true)
                Task {
                    StoreLock.retry()
                    // links that were taken back while the server could not be reached: tried again every time the app opens
                    if PushClient.revokesWaiting { PushClient.scheduleSync() }
                    await DeviceSync.sync()
                    await store.refreshActive()
                    TripStore.shared.createFromFlights(store)
                    TravelMode.shared.evaluate(store)
                    await MailWatcher.check(store: store)
                }
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            BackgroundRefresh.schedule()
            DiagLog.detail("hintergrund", "Hintergrund-Aktualisierung läuft")
            await StoreLock.retry()
            // flights first – the background budget is only ~30 s
            await TravelMode.shared.evaluate(FlightStore.shared)
            await FlightStore.shared.refreshActive(notify: true)
            await MailWatcher.check(store: FlightStore.shared, rounds: false)
        }
    }
}

enum BackgroundRefresh {
    static let identifier = "com.nobody430.skylog.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date().addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

struct ImportFile: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct RootView: View {
    @ObservedObject private var persistence = PersistenceFailure.shared
    @State private var importFile: ImportFile?
    @State private var attachFile: ImportFile?
    @State private var welcome = !AppMode.welcomed
    @State private var inviteMessage: String?
    /// An invitation that came in by link and waits for a yes
    @State private var inviteAsk: String?
    /// The server announced a new address and waits for a yes
    @State private var moveAsk: String? = UserDefaults.standard.string(forKey: "pendingServerMove")
    @State private var now: NowCard?

    private func showRequested() {
        guard NowCard.pending else { return }
        NowCard.pending = false
        now = NowCard.current() ?? NowCard()
    }

    var body: some View {
        TabView {
            TripsView()
                .tabItem { Label("Reisen", systemImage: "suitcase") }
            FlightListView()
                .tabItem { Label("Flüge", systemImage: "airplane") }
            StatsView()
                .tabItem { Label("Statistik", systemImage: "chart.bar.xaxis") }
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape") }
        }
        .tint(Theme.accent)
        .safeAreaInset(edge: .top) {
            if let warning = persistence.warning {
                HStack {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(.orange)
                    Spacer()
                    Button("OK") { persistence.warning = nil }
                }
                .padding().background(.regularMaterial)
            }
        }
        // shaking the phone shows what is on right now: the flight, the way to the stay, how to get in
        .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
            guard now == nil, let card = NowCard.current() else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            now = card
        }
        // asked for by a shortcut or a link: shown even when nothing is on, so the tap is answered
        .onReceive(NotificationCenter.default.publisher(for: .showNow)) { _ in showRequested() }
        .task { showRequested(); Notifier.sweep(); Secrets.migrate(); BookingStore.shared.refreshAccess(); TripStore.shared.shareWithWidget() }
        .sheet(isPresented: Binding(get: { now != nil }, set: { if !$0 { now = nil } })) {
            if let now { NowCardView(card: now) }
        }
        .fullScreenCover(isPresented: $welcome) { WelcomeView().preferredColorScheme(.dark) }
        .alert(inviteMessage ?? "", isPresented: Binding(get: { inviteMessage != nil }, set: { if !$0 { inviteMessage = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .alert(String(localized: "Einladung annehmen?"), isPresented: Binding(get: { inviteAsk != nil }, set: { if !$0 { inviteAsk = nil } }), presenting: inviteAsk) { link in
            Button(String(localized: "Annehmen")) {
                Task {
                    inviteMessage = await Invite.accept(link) ?? String(localized: "Einladung eingelöst. Flugsuche und Live-Status sind jetzt eingeschaltet.")
                    if Invite.active { PushClient.scheduleSync() }
                }
            }
            Button(String(localized: "Abbrechen"), role: .cancel) {}
        } message: { link in
            Text(String(localized: "Deine Flüge werden dann an den Server \(Invite.parse(link)?.server ?? "") geschickt, damit er sie für dich nachschlägt. Nimm nur Einladungen von Leuten an, die du kennst."))
        }
        .onReceive(NotificationCenter.default.publisher(for: .serverMoved)) { moveAsk = $0.object as? String }
        .alert(String(localized: "Server umgezogen?"), isPresented: Binding(get: { moveAsk != nil }, set: { if !$0 { moveAsk = nil } }), presenting: moveAsk) { _ in
            Button(String(localized: "Neue Adresse übernehmen")) { PushClient.acceptMove() }
            Button(String(localized: "Später"), role: .cancel) {}
        } message: { host in
            Text(String(localized: "Dein Server meldet, dass er jetzt unter \(host) erreichbar ist. Übernimm das nur, wenn du ihn selbst umgezogen hast: Dein Server-Passwort und deine Flüge gehen dann dorthin."))
        }
        .onOpenURL { url in
            // an invitation link: awaymate://invite?s=server&c=code
            if url.scheme?.lowercased() == "awaymate", url.host?.lowercased() == "now" {
                NowCard.pending = true
                showRequested()
                return
            }
            if url.scheme?.lowercased() == "awaymate" {
                // A link alone changes nothing: whoever taps it sees where their flights would go and says yes or no.
                if url.host?.lowercased() == "invite", Invite.parse(url.absoluteString) != nil { inviteAsk = url.absoluteString }
                return
            }
            guard url.isFileURL else { return }
            // PDFs, images and Wallet passes are documents for a flight; everything else goes to the import
            if ["pdf", "png", "jpg", "jpeg", "heic", "pkpass"].contains(url.pathExtension.lowercased()) {
                attachFile = ImportFile(url: url)
            } else {
                importFile = ImportFile(url: url)
            }
        }
        .sheet(item: $importFile) { file in
            ImportView(initialFile: file.url)
        }
        .sheet(item: $attachFile) { file in
            AttachDocumentView(url: file.url) {
                // let the first sheet close before the import opens
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { importFile = ImportFile(url: file.url) }
            }
        }
    }
}
