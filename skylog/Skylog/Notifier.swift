import Foundation
import UserNotifications

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    static let newFlightCategory = "NEWFLIGHT"
    static let addAction = "ADD_FLIGHT"
    static let ignoreAction = "IGNORE_FLIGHT"

    static func registerCategories() {
        let add = UNNotificationAction(identifier: addAction, title: String(localized: "Hinzufügen"), options: [.authenticationRequired])
        let ignore = UNNotificationAction(identifier: ignoreAction, title: String(localized: "Ignorieren"), options: [.destructive, .authenticationRequired])
        let category = UNNotificationCategory(identifier: newFlightCategory, actions: [add, ignore], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        guard let pendingID = (info["pendingID"] as? String).flatMap(UUID.init(uuidString:)) else {
            completionHandler()
            return
        }
        let action = response.actionIdentifier
        DispatchQueue.main.async {
            if action == Self.addAction {
                FlightStore.shared.acceptPending(pendingID)
            } else if action == Self.ignoreAction {
                FlightStore.shared.ignorePending(pendingID)
            }
            completionHandler()
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}

enum Notifier {
    /// `ownNotice`: something only the phone can know, so it is posted here also when a push server is set up
    /// (everything else is then announced by the server).
    struct Change { let title: String; let body: String; var ownNotice = false }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func post(id: String, title: String, body: String, category: String? = nil, userInfo: [String: String] = [:]) {
        let content = UNMutableNotificationContent()
        if let category { content.categoryIdentifier = category }
        content.userInfo = userInfo
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    // MARK: Change detection

    static func changes(old: Flight, new: Flight) -> [Change] {
        var result: [Change] = []
        let n = new.number

        let oldStatus = old.normalizedStatus, newStatus = new.normalizedStatus
        // No "ist gelandet" an hour later when the app is opened again
        func recent(_ d: Date?) -> Bool { d.map { Date().timeIntervalSince($0) < 45 * 60 } ?? true }
        let stale = (newStatus == .arrived && !recent(new.arrival.runway ?? new.arrival.best))
            || (newStatus.isAirborne && !recent(new.departure.runway ?? new.departure.best))
        if oldStatus != newStatus && !stale {
            switch newStatus {
            case .boarding:
                result.append(Change(title: String(localized: "\(n): Boarding"), body: String(localized: "Boarding hat begonnen") + (new.departure.gate.map { String(localized: " an Gate \($0)") } ?? "") + "."))
            case .gateClosed:
                result.append(Change(title: String(localized: "\(n): Gate geschlossen"), body: String(localized: "Das Gate ist geschlossen.")))
            case .taxiing:
                result.append(Change(title: String(localized: "\(n): Gate verlassen"), body: String(localized: "Rollt zur Startbahn.")))
            case .departed, .enRoute:
                if !oldStatus.isAirborne {
                    result.append(Change(title: String(localized: "\(n) ist gestartet"), body: String(localized: "Ankunft in \(new.arrival.displayCity) um \(Fmt.time(new.arrival.best, new.arrival.tz)).")))
                }
            case .arrived:
                result.append(Change(title: String(localized: "\(n) ist gelandet"), body: String(localized: "Willkommen in \(new.arrival.displayCity)!") + (new.arrival.baggageBelt.map { String(localized: " Gepäckband \($0).") } ?? "")))
                let comp = Compensation.check(new)
                if comp.status == .eligible {
                    // (an unknown distance leaves only the least it can be)
                    let title = comp.exact ? String(localized: "\(n): \(comp.amountEUR) € Entschädigung möglich")
                                           : String(localized: "\(n): mindestens \(comp.amountEUR) € Entschädigung möglich")
                    result.append(Change(title: title, body: String(localized: "Ankunft über 3 Stunden zu spät – in Awaymate den Antrag erstellen.")))
                }
            case .canceled:
                result.append(Change(title: String(localized: "\(n) annulliert"), body: String(localized: "Dein Flug nach \(new.arrival.displayCity) wurde annulliert.")))
            case .diverted:
                result.append(Change(title: String(localized: "\(n) umgeleitet"), body: String(localized: "Der Flug wurde umgeleitet.")))
            default:
                break
            }
            // A flight that counted as cancelled (a mail said so, or the data source did) and is listed as running
            // again comes back with its reminders and pushes. Not silently: the traveller may no longer be on it.
            if oldStatus == .canceled && !newStatus.isFinal {
                result.append(Change(title: String(localized: "\(n): wieder als geplant geführt"),
                                     body: String(localized: "Der Flug galt als annulliert, die Flugdaten führen ihn wieder. Fliegst du nicht mit, lösche ihn in Awaymate."),
                                     ownNotice: true))
            }
        }

        if let g = new.departure.gate, g != old.departure.gate {
            let title = old.departure.gate == nil ? String(localized: "\(n): Gate \(g)") : String(localized: "\(n): Gate-Wechsel")
            let body = old.departure.gate.map { String(localized: "Neues Gate \(g) (vorher \($0)).") } ?? String(localized: "Abflug von Gate \(g).")
            result.append(Change(title: title, body: body + (new.departure.terminal.map { String(localized: " Terminal \($0).") } ?? "")))
        } else if let t = new.departure.terminal, t != old.departure.terminal, old.departure.terminal != nil {
            result.append(Change(title: String(localized: "\(n): Terminal-Wechsel"), body: String(localized: "Abflug jetzt von Terminal \(t).")))
        }

        if !newStatus.isAirborne && !newStatus.isFinal,
           let oldTime = old.lastNotifiedDeparture ?? old.departure.best, let newTime = new.departure.best,
           abs(newTime.timeIntervalSince(oldTime)) >= 5 * 60 {
            let delay = Fmt.delay(new.departure.delayMinutes).map { " (\($0))" } ?? ""
            result.append(Change(title: String(localized: "\(n): Neue Abflugzeit"), body: String(localized: "Abflug jetzt \(Fmt.time(newTime, new.departure.tz))\(delay).")))
        }

        if newStatus.isAirborne, let oldTime = old.arrival.best, let newTime = new.arrival.best,
           abs(newTime.timeIntervalSince(oldTime)) >= 10 * 60 {
            result.append(Change(title: String(localized: "\(n): Neue Ankunftszeit"), body: String(localized: "Ankunft jetzt \(Fmt.time(newTime, new.arrival.tz)).")))
        }

        // Baggage belt only makes sense shortly before / after landing (airlines publish early guesses)
        let nearArrival = new.arrival.best.map { $0.timeIntervalSinceNow < 45 * 60 } ?? false
        let beltRelevant = (newStatus.isAirborne && nearArrival) || (newStatus == .arrived && oldStatus == .arrived)
        if let b = new.arrival.baggageBelt, b != old.arrival.baggageBelt, beltRelevant {
            result.append(Change(title: String(localized: "\(n): Gepäckband \(b)"), body: String(localized: "Dein Gepäck kommt auf Band \(b).")))
        }
        return result
    }

    // MARK: Reminders

    private static func reminderIDs(_ f: Flight) -> [String] {
        ["\(f.id)-checkin", "\(f.id)-boarding", "\(f.id)-landing"]
    }

    /// Everything planned for this flight – also "on to the stay" and "time to leave for the airport", which a
    /// deleted flight used to keep and fire days later.
    static func cancelReminders(for f: Flight) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: reminderIDs(f) + ["\(f.id)-hotel-in", "\(f.id)-hotel-out"])
    }

    /// Removes planned reminders whose flight no longer exists, is over or was cancelled (deleted on this or another device, or
    /// left behind by an older version). Reminder ids start with the flight's id.
    @MainActor
    static func sweep() {
        // nothing is known while the flights could not be read yet – every reminder would look like a leftover
        guard !StoreLock.waiting else { return }
        let center = UNUserNotificationCenter.current()
        Task {
            let pending = await center.pendingNotificationRequests()
            guard !StoreLock.waiting else { return }
            // Read current flights after suspension, so a just-added flight cannot lose its reminders.
            let alive = Set(FlightStore.shared.flights.filter { !$0.isPast && $0.normalizedStatus != .canceled }.map { $0.id.uuidString })
            let stale = pending.map(\.identifier).filter { id in
                guard id.count > 36, UUID(uuidString: String(id.prefix(36))) != nil else { return false }
                return !alive.contains(String(id.prefix(36)).uppercased())
            }
            if !stale.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: stale)
                DiagLog.add("reminder", "\(stale.count) Erinnerungen zu gelöschten oder vergangenen Flügen entfernt")
            }
        }
    }

    static func scheduleReminders(for f: Flight) {
        cancelReminders(for: f)
        guard Settings.reminders, !f.isPast, !f.normalizedStatus.isFinal else { return }
        let ids = reminderIDs(f)

        if let dep = f.departure.best {
            schedule(id: ids[0], at: dep.addingTimeInterval(-3 * 3600),
                     title: String(localized: "\(f.number) nach \(f.arrival.displayCity)"),
                     body: String(localized: "Abflug in 3 Stunden um \(Fmt.time(dep, f.departure.tz))") + (f.departure.terminal.map { String(localized: ", Terminal \($0)") } ?? "") + ".")
            // While the aircraft is still on its way in, boarding cannot begin before it is there: the reminder waits
            // for its landing instead of announcing boarding for a plane that is still in the air.
            var boarding = dep.addingTimeInterval(-45 * 60)
            if let plane = f.inbound, !plane.landed, !plane.isCanceled, let lands = plane.arrival {
                boarding = max(boarding, lands.addingTimeInterval(10 * 60))
            }
            schedule(id: ids[1], at: boarding,
                     title: String(localized: "\(f.number): Boarding bald"),
                     body: (f.departure.gate.map { String(localized: "Gate \($0) · ") } ?? "") + String(localized: "Abflug \(Fmt.time(dep, f.departure.tz))."))
        }
        if let arr = f.arrival.best {
            schedule(id: ids[2], at: arr.addingTimeInterval(-20 * 60),
                     title: String(localized: "\(f.number): Landung in ca. 20 Min."),
                     body: String(localized: "Ankunft \(Fmt.time(arr, f.arrival.tz)) in \(f.arrival.displayCity)") + (f.arrival.baggageBelt.map { String(localized: ", Gepäckband \($0)") } ?? "") + ".")
        }
    }

    private static func schedule(id: String, at date: Date, title: String, body: String) {
        let interval = date.timeIntervalSinceNow
        guard interval > 60 else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
