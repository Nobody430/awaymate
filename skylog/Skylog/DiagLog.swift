import Foundation
import MetricKit
import UIKit

/// Small diagnostic log on the device (last ~800 lines) that the user can share when something looks wrong.
/// Never contains API keys, tokens or mail contents – only what the app did and what the data sources answered.
enum DiagLog {
    private static let url = URL.documentsDirectory.appending(path: "diagnose.log")
    private static let queue = DispatchQueue(label: "skylog.diaglog")
    /// How much is written: nothing, the usual, or every step (for hunting a fault).
    enum Level: Int, CaseIterable, Identifiable {
        case off = 0, normal = 1, detailed = 2
        var id: Int { rawValue }
        var label: String {
            switch self {
            case .off: return String(localized: "Aus")
            case .normal: return String(localized: "Normal")
            case .detailed: return String(localized: "Ausführlich")
            }
        }
    }
    static var level: Level {
        get { Level(rawValue: UserDefaults.standard.object(forKey: "diagLevel") as? Int ?? 1) ?? .normal }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "diagLevel") }
    }
    /// The detailed log holds about four times as much.
    private static var maxBytes: Int { level == .detailed ? 700_000 : 160_000 }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "MM-dd HH:mm:ss'Z'"
        return f
    }()

    /// A step that only matters when a fault is hunted (level "detailed").
    static func detail(_ area: String, _ text: @autoclosure () -> String) {
        guard level == .detailed else { return }
        add(area, text())
    }

    /// Written at once and in this very moment – for the last words before the app goes down.
    static func addNow(_ area: String, _ text: String) {
        guard level != .off else { return }
        let line = "\(stamp.string(from: Date())) [\(area)] \(text)\n"
        var data = (try? Data(contentsOf: url)) ?? Data()
        data.append(Data(line.utf8))
        try? data.write(to: url, options: .atomic)
    }

    static func add(_ area: String, _ text: String) {
        guard level != .off else { return }
        let line = "\(stamp.string(from: Date())) [\(area)] \(text)\n"
        queue.async {
            var data = (try? Data(contentsOf: url)) ?? Data()
            data.append(Data(line.utf8))
            if data.count > maxBytes {
                // keep the newer half, cut at a line break
                let tail = data.suffix(maxBytes / 2)
                if let nl = tail.firstIndex(of: 0x0A) { data = Data(tail[tail.index(after: nl)...]) } else { data = Data(tail) }
            }
            try? data.write(to: url, options: .atomic)
        }
    }

    /// File to share: the log plus a header describing the setup (no secrets).
    @MainActor
    static func exportURL(flights: [Flight]) -> URL? {
        let d = UserDefaults.standard
        let info = Bundle.main.infoDictionary
        var head = "Awaymate Diagnose\n"
        head += "Version \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?")), iOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        head += "Sprache \(Bundle.main.preferredLocalizations.first ?? "?"), Zeitzone \(TimeZone.current.identifier)\n"
        head += "Datenquelle \(d.string(forKey: "provider") ?? "aerodatabox"), FlightAware-Key \(FlightAware.hasKey ? "ja" : "nein"), AeroDataBox-Key \(Settings.hasKey ? "ja" : "nein")\n"
        head += "Push-Server \((d.string(forKey: "pushServerURL") ?? "").isEmpty ? "nein" : "ja"), Reisemodus \(d.object(forKey: "travelMode") as? Bool ?? true ? "an" : "aus"), Geräte-Abgleich \(d.bool(forKey: "deviceSync") ? "an" : "aus")\n"
        head += "Abfragen diesen Monat \(Usage.thisMonth)\n"
        head += state()
        head += "\nAktive Flüge:\n"
        let iso = ISO8601DateFormatter()
        for f in flights where !f.isPast {
            let p = f.lastPosition.map { "pos \(String(format: "%.3f/%.3f", $0.lat, $0.lon)) \($0.source) \(iso.string(from: $0.timestamp))" } ?? "pos –"
            head += "- \(f.number) \(f.departure.code)→\(f.arrival.code) status=\(f.status ?? "nil") dep=\(f.departure.best.map(iso.string(from:)) ?? "–") arr=\(f.arrival.best.map(iso.string(from:)) ?? "–") gate=\(f.departure.gate ?? "–") cs=\(f.callSign ?? "–") hex=\(f.icao24 ?? "–") reg=\(f.aircraftReg ?? "–") \(p)\n"
        }
        head += "\nProtokoll (UTC, neueste unten):\n"
        let body = queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "(leer)\n" }
        let out = FileManager.default.temporaryDirectory.appending(path: "Awaymate-Diagnose.txt")
        guard (try? Data((head + body).utf8).write(to: out, options: .atomic)) != nil else { return nil }
        return out
    }

    static func clear() { queue.async { try? FileManager.default.removeItem(at: url) } }

    /// Where things are kept and what is switched on – as yes/no and numbers, never a value. This is what answers
    /// "is my key still there", "did the door code move", "does the sync share the profile".
    @MainActor
    private static func state() -> String {
        let d = UserDefaults.standard
        let yes = { (b: Bool) in b ? "ja" : "nein" }
        var out = "Protokollstufe \(level.label), Gerät \(UIDevice.current.model), Stromsparmodus \(yes(ProcessInfo.processInfo.isLowPowerModeEnabled))\n"
        // secrets: in the keychain, and whether an older copy is still in the settings file
        let secrets = Secrets.names.sorted().map { key -> String in
            // (an empty entry is no copy of anything)
            let has = !Secrets.get(key).isEmpty, left = d.object(forKey: key)
            let old = left != nil && (left as? String) != ""
            return "\(key)=\(has ? "ja" : "–")\(old ? " (Altkopie in Einstellungen!)" : "")"
        }
        out += "Schlüsselbund: " + secrets.joined(separator: ", ") + "\n"
        let stays = BookingStore.shared.bookings
        let withCode = stays.filter { !($0.access ?? "").isEmpty }
        let inVault = withCode.filter { AccessVault.get($0.id) == $0.access }.count
        out += "Zugangshinweise: \(withCode.count) hinterlegt, davon \(inVault) im Schlüsselbund bestätigt, \(stays.filter { $0.accessSealed != nil }.count) Vorschläge offen\n"
        out += "Abgleich: Profil mit abgleichen \(yes(d.bool(forKey: "profileSync"))), Profil ausgefüllt \(yes(!Secrets.get("aboutMe").isEmpty || !Secrets.get("travelQuiz").isEmpty)), letzter Stand «\(DeviceSync.lastStatus ?? "–")»\n"
        out += "Connector: \(yes(d.bool(forKey: "mcpEnabled"))), Postfach-Prüfung \(yes(MailWatcher.enabled)), Einladung aktiv \(yes(Invite.active))\n"
        out += "Bestand: \(FlightStore.shared.flights.count) Flüge, \(TripStore.shared.trips.count) Reisen, \(stays.count) Buchungen\n"
        if let crash = d.string(forKey: "diagLastCrash") { out += "Letzter Absturz: \(crash)\n" }
        return out
    }

    // MARK: Crashes and unexpected ends

    /// Called once at launch.
    static func start() {
        let d = UserDefaults.standard
        let info = Bundle.main.infoDictionary
        let build = info?["CFBundleVersion"] as? String ?? "?"
        // The app was in front when it last ended, and never got to say goodbye: a crash, or iOS ended it.
        if d.bool(forKey: "diagInFront") {
            let note = "Die App wurde beim letzten Mal im Vordergrund unerwartet beendet (Build \(d.string(forKey: "diagBuild") ?? "?"))"
            add("absturz", note)
            d.set("\(stamp.string(from: Date())) \(note)", forKey: "diagLastCrash")
        }
        d.set(false, forKey: "diagInFront")
        d.set(build, forKey: "diagBuild")
        add("start", "App gestartet, Build \(build), iOS \(ProcessInfo.processInfo.operatingSystemVersionString), Stufe \(level.label)")
        // Errors of the older kind announce themselves – written down before the app ends.
        NSSetUncaughtExceptionHandler { exception in
            let where_ = exception.callStackSymbols.prefix(12).joined(separator: " | ")
            // Exception reasons may include user input or request contents.
            guard DiagLog.level != .off else { return }
            DiagLog.addNow("absturz", "Ausnahme \(exception.name.rawValue) @ \(where_)")
            UserDefaults.standard.set("Ausnahme \(exception.name.rawValue)", forKey: "diagLastCrash")
        }
        // iOS itself reports crashes and hangs of the last run (usually at the next start, sometimes a day later).
        MXMetricManager.shared.add(CrashReports.shared)
    }

    /// The app came to the front or left it.
    static func front(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "diagInFront")
        detail("app", on ? "im Vordergrund" : "im Hintergrund")
    }
}

/// Takes the crash and hang reports iOS collects and puts their essence into the log.
final class CrashReports: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashReports()

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard DiagLog.level != .off else { return }
        for payload in payloads {
            guard let top = try? JSONSerialization.jsonObject(with: payload.jsonRepresentation()) as? [String: Any] else { continue }
            for (key, title) in [("crashDiagnostics", "Absturz"), ("hangDiagnostics", "Hänger"), ("cpuExceptionDiagnostics", "CPU-Limit"),
                                 ("diskWriteExceptionDiagnostics", "Schreib-Limit")] {
                for entry in top[key] as? [[String: Any]] ?? [] {
                    let meta = entry["diagnosticMetaData"] as? [String: Any] ?? [:]
                    let facts = ["appBuildVersion", "osVersion", "exceptionType", "exceptionCode", "signal", "terminationReason", "hangDuration"]
                        .compactMap { k in meta[k].map { "\(k)=\($0)" } }.joined(separator: " ")
                    let frames = Self.frames(entry["callStackTree"] as? [String: Any]).prefix(14).joined(separator: " < ")
                    let line = "\(title) (von iOS gemeldet): \(facts)\(frames.isEmpty ? "" : " @ " + frames)"
                    DiagLog.add("absturz", line)
                    if key == "crashDiagnostics" { UserDefaults.standard.set(String(line.prefix(400)), forKey: "diagLastCrash") }
                }
            }
        }
    }

    /// The frames of the thread that went down, innermost first: "binary+offset".
    private static func frames(_ tree: [String: Any]?) -> [String] {
        let stacks = tree?["callStacks"] as? [[String: Any]] ?? []
        let stack = stacks.first { $0["threadAttributed"] as? Bool == true } ?? stacks.first
        var out: [String] = []
        var next = (stack?["callStackRootFrames"] as? [[String: Any]])?.first
        while let frame = next, out.count < 40 {
            out.append("\(frame["binaryName"] as? String ?? "?")+\(frame["offsetIntoBinaryTextSegment"] ?? "?")")
            next = (frame["subFrames"] as? [[String: Any]])?.first
        }
        return out
    }
}
