import Foundation
import Combine

/// Writes can fail before the root view is created or while another screen is open.
/// The counter changes synchronously, while publishing the warning waits for the main queue.
final class PersistenceFailure: ObservableObject {
    static let shared = PersistenceFailure()
    @Published var warning: String?
    private static let lock = NSLock()
    private static var failures = 0

    static var count: Int {
        lock.lock(); defer { lock.unlock() }
        return failures
    }

    static var keychainMessage: String {
        String(localized: "Der Schlüsselbund hat die Änderung nicht bestätigt. Prüfe den Eintrag und versuche es erneut.")
    }

    static var saveMessage: String {
        String(localized: "Die Änderung konnte nicht gespeichert werden. Prüfe den freien Speicher und versuche es erneut.")
    }

    static func report() { report(saveMessage) }

    static func report(_ message: String) {
        lock.lock()
        failures &+= 1
        lock.unlock()
        warn(message)
    }

    static func warn(_ message: String) {
        DispatchQueue.main.async { shared.warning = message }
    }
}

/// An unreadable file must never look like a writable, empty collection, even if a backup succeeded.
enum SafeFile {
    struct Loaded<T> {
        var value: T?
        /// false = file is damaged/unreadable; don't overwrite it
        var writable: Bool
        /// While unreadable or damaged, retry on unlock and suppress sync (see StoreLock).
        var locked = false
    }

    static func load<T: Decodable>(_ type: T.Type, from url: URL, decoder: JSONDecoder) -> Loaded<T> {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Loaded(value: nil, writable: true)
        } catch {
            if (error as? CocoaError)?.code != .fileReadNoPermission { reportUnreadable() }
            return Loaded(value: nil, writable: false, locked: true)
        }
        if let v = try? decoder.decode(T.self, from: data) { return Loaded(value: v, writable: true) }
        // Keep the original in place and make at most one extra copy across retries.
        let backup = url.deletingPathExtension().appendingPathExtension("defekt.json")
        try? data.write(to: backup, options: .withoutOverwriting)
        reportUnreadable()
        return Loaded(value: nil, writable: false, locked: true)
    }

    private static func reportUnreadable() {
        PersistenceFailure.report(String(localized: "Lokale Daten sind unlesbar. Die Datei bleibt geschützt und der Abgleich pausiert."))
    }
}

/// iOS can start the app in the background (a location change, a refresh) after the phone was switched on and before
/// it was unlocked for the first time. The files cannot be read then. The stores stay empty and unsaveable only until
/// reading works: this reads them again, and while one still waits nothing is sent anywhere as "no flights".
@MainActor
enum StoreLock {
    static var waiting: Bool { FlightStore.shared.locked || TripStore.shared.locked || BookingStore.shared.locked }

    /// Cheap when nothing waits. Called when iOS reports the data as readable and whenever the app comes to the front.
    static func retry() {
        FlightStore.shared.reloadIfLocked()
        TripStore.shared.reloadIfLocked()
        BookingStore.shared.reloadIfLocked()
    }
}
