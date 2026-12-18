import SwiftUI
import UIKit
import UserNotifications

// MARK: - What to do at home before leaving

/// The checklist for the time before a trip. How much is on it depends on how long you are away.
enum TripPrep {
    enum Group: String, CaseIterable, Identifiable {
        case early, week, day
        var id: String { rawValue }
        var label: String {
            switch self {
            case .early: String(localized: "Früh erledigen")
            case .week: String(localized: "In der Woche davor")
            case .day: String(localized: "Am Abreisetag")
            }
        }
        var icon: String {
            switch self {
            case .early: "calendar"
            case .week: "clock"
            case .day: "door.left.hand.open"
            }
        }
    }

    static func group(_ item: PackItem) -> Group { item.category.flatMap(Group.init(rawValue:)) ?? .week }

    static func items(days: Int, abroad: Bool) -> [PackItem] {
        var list: [(String, Group)] = []
        if abroad {
            list += [(String(localized: "Pass und Einreisebestimmungen prüfen"), .early),
                     (String(localized: "Reise- und Krankenversicherung fürs Ausland prüfen"), .early)]
        }
        if days >= 7 { list.append((String(localized: "Medikamente für die ganze Reise besorgen"), .early)) }
        if days >= 30 {
            list += [(String(localized: "Post umleiten oder lagern lassen"), .early),
                     (String(localized: "Daueraufträge für Miete und Rechnungen prüfen"), .early),
                     (String(localized: "Krankenkasse über den langen Aufenthalt informieren"), .early),
                     (String(localized: "Rezepte und Medikamentenvorrat mit dem Arzt klären"), .early)]
        }
        if days >= 90 {
            list += [(String(localized: "Abmeldung bei der Gemeinde und Steuerfragen klären"), .early),
                     (String(localized: "Vollmacht für eine Vertrauensperson ausstellen"), .early),
                     (String(localized: "Abos und Verträge pausieren oder kündigen (Fitness, Handy, ÖV)"), .early)]
        }
        if abroad {
            list += [(String(localized: "Kreditkarte fürs Reiseland freischalten und Limit prüfen"), .week),
                     (String(localized: "Roaming oder eSIM einrichten"), .week),
                     (String(localized: "Kopien von Pass und Tickets aufs Handy laden"), .week)]
        }
        if days >= 3 { list.append((String(localized: "Pflanzen giessen oder giessen lassen"), .week)) }
        if days >= 7 {
            list += [(String(localized: "Briefkasten leeren lassen oder Post zurückbehalten"), .week),
                     (String(localized: "Nachbarn oder Familie informieren, Schlüssel abgeben"), .week),
                     (String(localized: "Abwesenheitsnotiz für E-Mails einrichten"), .week)]
        }
        if days >= 14 {
            list += [(String(localized: "Rechnungen bezahlen, die in dieser Zeit fällig werden"), .week),
                     (String(localized: "Zeitung und Lieferungen pausieren"), .week)]
        }
        if days >= 30 {
            list += [(String(localized: "Tiefkühler und Kühlschrank leeren, abtauen und offen lassen"), .week),
                     (String(localized: "Auto: Batterie abklemmen oder jemanden fahren lassen"), .week)]
        } else {
            list.append((String(localized: "Verderbliches aus dem Kühlschrank aufbrauchen"), .day))
        }
        list += [(String(localized: "Abfall und Kompost rausbringen"), .day),
                 (String(localized: "Geräte ausstecken (TV, Ladegeräte, Kaffeemaschine)"), .day),
                 (String(localized: "Heizung herunterdrehen"), .day)]
        if days >= 14 {
            list += [(String(localized: "Wasser am Haupthahn abstellen"), .day),
                     (String(localized: "Boiler auf Ferienmodus stellen"), .day)]
        }
        list.append((String(localized: "Fenster und Türen schliessen"), .day))
        return list.map { PackItem(name: $0.0, category: $0.1.rawValue) }
    }
}

// MARK: - Checklists on paper

/// A checklist as an A4 PDF with boxes to tick.
@MainActor
enum ChecklistPDF {
    static func make(title: String, subtitle: String, groups: [(title: String, items: [PackItem])], days: Int) -> URL? {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 48
        guard let url = try? TripExport.url(title: title, suffix: "pdf") else { return nil }
        let ink = UIColor.black, grey = UIColor(white: 0.4, alpha: 1)
        do {
            try UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { ctx in
                var y: CGFloat = 0
                func newPage() { ctx.beginPage(); y = margin }
                func need(_ height: CGFloat) { if y + height > page.height - margin { newPage() } }
                func text(_ s: String, x: CGFloat, font: UIFont, color: UIColor) {
                    (s as NSString).draw(in: CGRect(x: x, y: y, width: page.width - margin - x, height: font.lineHeight + 2),
                                         withAttributes: [.font: font, .foregroundColor: color])
                }
                newPage()
                text(title, x: margin, font: .boldSystemFont(ofSize: 22), color: ink)
                y += 30
                text(subtitle, x: margin, font: .systemFont(ofSize: 11), color: grey)
                y += 26
                for group in groups where !group.items.isEmpty {
                    need(56)
                    text(group.title, x: margin, font: .boldSystemFont(ofSize: 13), color: ink)
                    y += 22
                    for item in group.items {
                        need(22)
                        let box = CGRect(x: margin, y: y + 1, width: 11, height: 11)
                        ink.setStroke()
                        let path = UIBezierPath(rect: box)
                        path.lineWidth = 0.8
                        path.stroke()
                        if item.done {
                            let tick = UIBezierPath()
                            tick.move(to: CGPoint(x: box.minX + 2, y: box.midY))
                            tick.addLine(to: CGPoint(x: box.minX + 4.5, y: box.maxY - 2.5))
                            tick.addLine(to: CGPoint(x: box.maxX - 2, y: box.minY + 2.5))
                            tick.lineWidth = 1.4
                            tick.stroke()
                        }
                        let detail = [item.perDay == true ? String(localized: "für \(days) Tage") : nil, item.note].compactMap { $0 }.filter { !$0.isEmpty }
                        let line = NSMutableAttributedString(string: item.name, attributes: [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: ink])
                        if !detail.isEmpty {
                            line.append(NSAttributedString(string: "  " + detail.joined(separator: " · "),
                                                           attributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: grey]))
                        }
                        line.draw(with: CGRect(x: margin + 20, y: y, width: page.width - 2 * margin - 20, height: 16),
                                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
                        y += 20
                    }
                    y += 10
                }
            }
        } catch { return nil }
        return url
    }
}

// MARK: - Connector for AI assistants

/// Connector (MCP) on the user's own server, for Claude, ChatGPT and other assistants. Off until switched on here.
/// An assistant has to sign in with the connector password; whether it may also change things is a separate switch.
@MainActor
enum AssistantConnector {
    private static let defaults = UserDefaults.standard

    static var password: String { Keychain.get("mcpPassword") ?? "" }
    static var enabled: Bool { defaults.bool(forKey: "mcpEnabled") && password.count >= minimumLength }
    static var mayWrite: Bool { defaults.bool(forKey: "mcpWrite") }
    static var shareCodes: Bool { defaults.bool(forKey: "mcpCodes") }
    /// The server confirmed the setting it was last sent.
    static var confirmed: Bool { defaults.bool(forKey: "mcpConfirmed") }
    static let minimumLength = 10
    /// The server takes no longer one: it would keep the old password and say nothing.
    static let maximumLength = 200

    static var url: URL? {
        guard enabled, DeviceSync.enabled else { return nil }
        return PushClient.endpoint("/mcp")
    }

    /// Stores the setting and tells the server. `password`: nil keeps the current one. `revoke`: every assistant
    /// has to sign in again. Returns nil when the server took it, otherwise what went wrong.
    static func set(on: Bool, write: Bool, codes: Bool, password new: String? = nil, revoke: Bool = false) async -> String? {
        if let new, !Keychain.set(new, for: "mcpPassword") { return PersistenceFailure.keychainMessage }
        defaults.set(on, forKey: "mcpEnabled")
        defaults.set(write, forKey: "mcpWrite")
        defaults.set(codes, forKey: "mcpCodes")
        defaults.set(Date().timeIntervalSince1970, forKey: "mcpChangedAt")
        return await send(password: new, revoke: revoke)
    }

    /// What the server is told with every sync: nil on devices where the connector was never touched. The server
    /// keeps the newest setting, so a device where it was switched off long ago cannot undo what another set later.
    /// Only the dedicated connector request carries the password.
    static var serverState: [String: Any]? {
        guard defaults.object(forKey: "mcpEnabled") != nil else { return nil }
        // A temporarily locked keychain is not a request to deactivate the connector on every device.
        let on = defaults.bool(forKey: "mcpEnabled")
        guard !on || enabled else { return nil }
        return ["on": on, "write": mayWrite, "codes": shareCodes, "changedAt": defaults.double(forKey: "mcpChangedAt")]
    }

    static func replyError(_ data: Data, requestedOn: Bool) -> String? {
        struct Reply: Decodable {
            let ok, applied, on, needsPassword: Bool
        }
        let unexpected = String(localized: "Unerwartete Antwort vom Server.")
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data), reply.ok else { return unexpected }
        guard reply.applied else {
            return String(localized: "Auf einem anderen Gerät wurde der Connector später geändert. Schalte ihn hier nochmals um, damit diese Einstellung gilt.")
        }
        if requestedOn, reply.needsPassword {
            return String(localized: "Der Server hat das Connector-Passwort nicht angenommen. Speichere hier ein neues mit 10 bis 200 Zeichen.")
        }
        return reply.on == requestedOn ? nil : unexpected
    }

    /// Sends the setting on its own (not with the flight sync, which needs notifications to be allowed).
    @discardableResult
    static func send(password: String? = nil, revoke: Bool = false) async -> String? {
        defaults.set(false, forKey: "mcpConfirmed")
        if revoke { defaults.set(true, forKey: "mcpRevokePending") }
        // the connector password only ever goes to the own server, never to one a guest was invited to
        guard PushClient.isOwner, var state = serverState, let url = PushClient.endpoint("/mcp-config") else { return String(localized: "Kein Server eingerichtet.") }
        // the server has the password only as a fingerprint; send it again whenever the connector is on, so a server
        // that was set up anew knows it as well
        let requestedOn = state["on"] as? Bool == true
        let changedAt = defaults.double(forKey: "mcpChangedAt")
        if requestedOn {
            let secret = password ?? Self.password
            guard secret.count >= minimumLength, secret.utf16.count <= maximumLength else { return PersistenceFailure.keychainMessage }
            state["password"] = secret
        }
        // "sign everyone out" stays asked for until the server has taken it: a second try after a failed one used to
        // go out without it, succeeded – and nobody was signed out
        let revoking = defaults.bool(forKey: "mcpRevokePending")
        if revoking { state["revoke"] = true }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(PushClient.serverToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: state)
        do {
            let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else {
                return code == 404 || code == 400 ? String(localized: "Dein Server kennt den Connector noch nicht. Er muss zuerst aktualisiert werden.")
                    : String(localized: "Der Server hat die Einstellung nicht angenommen (Fehler \(code)).")
            }
            guard changedAt == defaults.double(forKey: "mcpChangedAt"),
                  PushClient.isOwner, PushClient.endpoint("/mcp-config") == url else {
                return String(localized: "Unerwartete Antwort vom Server.")
            }
            if let problem = replyError(data, requestedOn: requestedOn) { return problem }
            if revoking { defaults.removeObject(forKey: "mcpRevokePending") }
            defaults.set(true, forKey: "mcpConfirmed")
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

// MARK: - Reminder before a trip

/// Three days before a trip: what is still open on the packing list and the checklist for home.
@MainActor
enum TripReminders {
    private static var pending: Task<Void, Never>?

    static func schedule(_ trips: [Trip]) {
        let previous = pending
        previous?.cancel()
        let center = UNUserNotificationCenter.current()
        let wanted = Settings.reminders
        pending = Task {
            // Finish any notification already being added before taking the list to clear.
            await previous?.value
            guard !Task.isCancelled else { return }
            // also the reminders of trips that no longer exist (deleted here or on another device)
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("trip-") }
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard wanted else { return }
            let cal = Calendar.current
            for trip in trips {
                guard !Task.isCancelled else { return }
                let pack = trip.packing.filter { !$0.done }.count, prep = (trip.prep ?? []).filter { !$0.done }.count
                guard pack + prep > 0,
                      let day = cal.date(byAdding: .day, value: -3, to: trip.startDay),
                      let at = cal.date(bySettingHour: 18, minute: 0, second: 0, of: day), at.timeIntervalSinceNow > 60 else { continue }
                let content = UNMutableNotificationContent()
                content.title = String(localized: "\(trip.name) in 3 Tagen")
                content.body = String(localized: "Noch offen: \(pack) zum Einpacken, \(prep) zum Erledigen. Die Listen findest du in der Reise.")
                content.sound = .default
                try? await center.add(UNNotificationRequest(identifier: "trip-\(trip.id)-open", content: content,
                                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: at.timeIntervalSinceNow, repeats: false)))
            }
        }
    }
}
