import Foundation

/// Keeps the keys and settings in the keychain as well. The keychain survives deleting the app, the normal
/// settings do not – so after a reinstall the keys are back without typing them in again.
enum SettingsBackup {
    private static let account = "settingsBackup"
    private static let strings = ["apiKey", "flightawareKey", "anthropicKey", "openaiKey", "openaiModel", "aiProvider", "provider",
                                  "outlookClientID", "passengerName", "pushServerURL", "pushServerToken", "homeStation", "homeAirport",
                                  "passportExpiry", "travelQuiz", "personalPacking", "aboutMe"]
    private static let flags = ["autoRefresh", "notifyChanges", "reminders", "liveActivities", "mailWatch", "mailAutoAdd",
                                "travelMode", "deviceSync", "profileSync"]

    /// Writes the ordinary settings to the keychain (only when something changed). Keys and passwords are not part
    /// of it any more: they have their own keychain entries (see Secrets) and survive a reinstall by themselves.
    static func save() {
        let d = UserDefaults.standard
        guard d.bool(forKey: "installSeen") else { return }
        var out: [String: Any] = [:]
        for k in strings where !Secrets.names.contains(k) { if let v = d.string(forKey: k), !v.isEmpty { out[k] = v } }
        for k in flags { if let v = d.object(forKey: k) as? Bool { out[k] = v } }
        // never overwrite a good backup with an empty one (e.g. right after a reinstall, before the restore)
        guard !out.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: out, options: .sortedKeys),
              let text = String(data: data, encoding: .utf8), text != Keychain.get(account) else { return }
        Keychain.set(text, for: account)
    }

    /// After a reinstall: the settings file is empty, but there is a backup in the keychain → bring everything back.
    /// Only on the very first start of an installation; an app that is merely updated keeps what it has, so a key
    /// that was deleted on purpose does not come back. Returns true when settings were restored.
    @discardableResult
    static func restoreIfNeeded() -> Bool {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "installSeen") else { return false }
        let used = (strings + flags + ["welcomed"]).contains { d.object(forKey: $0) != nil }
        let (backup, readable) = Keychain.read(account)
        guard used || readable else { return false }
        d.set(true, forKey: "installSeen")
        guard !used, let text = backup, let data = text.data(using: .utf8),
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any], !saved.isEmpty else { return false }
        for (k, v) in saved where strings.contains(k) || flags.contains(k) {
            // a backup written by an older build still carries keys: they go where keys belong, unless one is there already
            if Secrets.names.contains(k) {
                if let text = v as? String, Secrets.get(k).isEmpty { Secrets.set(text, for: k) }
            } else if !(v is NSNull) {
                // (an empty value is no settings value and would stop the app)
                d.set(v, forKey: k)
            }
        }
        return true
    }
}
