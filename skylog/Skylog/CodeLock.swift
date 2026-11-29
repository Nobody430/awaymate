import LocalAuthentication
import SwiftUI

/// Door codes and key-box notes stay covered until the owner shows their face (or types the phone's code).
/// Once opened they stay visible for five minutes or until the app goes to the background.
@Observable
final class CodeLock {
    static let shared = CodeLock()
    static let key = "accessLock"
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private var openUntil: Date = .distantPast
    private var asking = false
    /// Why the codes cannot be opened on this phone right now (no passcode set, Face ID locked …)
    private(set) var problem: String?

    var isOpen: Bool { !Self.enabled || Date() < openUntil }

    /// The symbol that fits this phone: Face ID, Touch ID or the code.
    static var symbol: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        default: return "lock.fill"
        }
    }

    @MainActor @discardableResult
    func unlock() async -> Bool {
        if isOpen { return true }
        guard !asking else { return false }
        asking = true
        defer { asking = false }
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // the check is not available: the codes stay covered, and the reason is said
            problem = (error as? LAError)?.code == .passcodeNotSet
                ? String(localized: "Auf diesem iPhone ist kein Code eingerichtet. Richte einen ein (Einstellungen → Face ID & Code) oder schalte den Schutz in den Einstellungen von Awaymate aus.")
                : String(localized: "Die Prüfung mit Face ID oder Code ist gerade nicht möglich. Versuche es gleich nochmals.")
            return false
        }
        problem = nil
        let ok = (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication,
                                                localizedReason: String(localized: "Zugang zur Unterkunft anzeigen"))) ?? false
        if ok { open() }
        return ok
    }

    /// Open for five minutes; then the codes cover themselves again, also on a screen that stays open.
    @MainActor private func open() {
        let until = Date().addingTimeInterval(300)
        openUntil = until
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(301))
            if let self, self.openUntil == until { self.openUntil = .distantPast }
        }
    }

    @MainActor func lock() { openUntil = .distantPast }

    /// Asks for Face ID or the phone's code every time (switching the protection off must not be possible for someone
    /// who just picked up an unlocked phone). A phone without any code has nothing to ask with.
    @MainActor func confirmOwner(_ reason: String) async -> Bool {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return (error as? LAError)?.code == .passcodeNotSet
        }
        return (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    /// Leaving the app (app switcher, control centre): cover the codes before iOS takes its picture of the screen,
    /// but not while the Face ID question itself is up.
    @MainActor func lockOnLeave() { if !asking { lock() } }
}

/// The code in large letters with a copy button, or a button to open it.
struct LockedCode: View {
    let code: String
    var askAtOnce = false
    private var lock = CodeLock.shared

    init(code: String, askAtOnce: Bool = false) {
        self.code = code
        self.askAtOnce = askAtOnce
    }

    var body: some View {
        if lock.isOpen {
            VStack(alignment: .leading, spacing: 10) {
                Text(code)
                    .font(.system(size: 40, weight: .bold))
                    .minimumScaleFactor(0.5)
                // copied this way it stays on this phone and leaves the clipboard after ten minutes
                Button { Safe.copyPrivate(code) } label: { Label("Zugang kopieren", systemImage: "doc.on.doc") }
                    .buttonStyle(.bordered)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Button { Task { await lock.unlock() } } label: {
                    Label("Code anzeigen", systemImage: CodeLock.symbol)
                }
                .buttonStyle(.borderedProminent)
                if let p = lock.problem { Text(p).font(.footnote).foregroundStyle(.secondary) }
            }
            .task { if askAtOnce { await lock.unlock() } }
        }
    }
}
