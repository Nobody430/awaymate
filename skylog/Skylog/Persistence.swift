import Foundation

/// Loads a JSON file without ever risking the data: if the file exists but can't be read,
/// a copy is kept and saving is blocked (otherwise the next save would overwrite everything with an empty list).
enum SafeFile {
    struct Loaded<T> {
        var value: T?
        /// false = file is damaged/unreadable; don't overwrite it
        var writable: Bool
        /// true = the file is there but cannot be read right now: the phone has not been unlocked since it was
        /// switched on. Nothing is known yet – the store reads the file again as soon as it can (see StoreLock).
        var locked = false
    }

    static func load<T: Decodable>(_ type: T.Type, from url: URL, decoder: JSONDecoder) -> Loaded<T> {
        guard FileManager.default.fileExists(atPath: url.path) else { return Loaded(value: nil, writable: true) }
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            // "no permission" for a file of our own means: locked until the phone is unlocked for the first time
            return Loaded(value: nil, writable: false, locked: (error as? CocoaError)?.code == .fileReadNoPermission)
        }
        if let v = try? decoder.decode(T.self, from: data) { return Loaded(value: v, writable: true) }
        let stamp = Int(Date().timeIntervalSince1970)
        let backup = url.deletingPathExtension().appendingPathExtension("defekt-\(stamp).json")
        let saved = (try? data.write(to: backup, options: .atomic)) != nil
        // with a safe copy on disk we may continue with an empty list
        return Loaded(value: nil, writable: saved)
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
