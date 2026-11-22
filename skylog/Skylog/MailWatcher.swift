import Foundation

/// Periodically checks new mails for flight bookings, changes and cancellations.
@MainActor
enum MailWatcher {
    static var enabled: Bool { UserDefaults.standard.object(forKey: "mailWatch") as? Bool ?? true }
    static var autoAdd: Bool { UserDefaults.standard.bool(forKey: "mailAutoAdd") }

    private static var lastCheck: Date? {
        get { UserDefaults.standard.object(forKey: "lastMailCheck") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "lastMailCheck") }
    }

    private static var running = false

    /// Shown in the settings so a silently failing watcher is noticed.
    static var lastError: String? { UserDefaults.standard.string(forKey: "mailWatchError") }
    private static func seenFailure(_ e: Error) {
        UserDefaults.standard.set("\(Date().formatted(date: .abbreviated, time: .shortened)): \(e.localizedDescription)", forKey: "mailWatchError")
    }

    /// Manual check ("sync" button): reads the mails received since the last check and says what came of it.
    /// `rescanDays`: read the mails of the last days again, also the ones already processed (e.g. after deleting a flight by mistake).
    static func checkNow(store: FlightStore, rescanDays: Int? = nil) async -> String {
        guard OutlookAuth.shared.isConnected else {
            return String(localized: "Outlook ist nicht verbunden. Verbinde dein Postfach unter Flüge → + → Aus E-Mails importieren.")
        }
        guard !running else { return String(localized: "Die Mails werden gerade schon geprüft.") }
        let flightsBefore = store.flights.count + store.pending.count
        let known = Dictionary(uniqueKeysWithValues: BookingStore.shared.bookings.map { ($0.id, $0) })
        let errorBefore = lastError
        await check(store: store, force: true, rescanDays: rescanDays)
        if let error = lastError, error != errorBefore { return String(localized: "Die Mails konnten nicht geprüft werden: \(error)") }
        let flights = max(0, store.flights.count + store.pending.count - flightsBefore)
        let bookings = BookingStore.shared.bookings.filter { known[$0.id] != $0 }.count
        if flights == 0 && bookings == 0 { return String(localized: "Keine neuen Flüge oder Buchungen in deinen Mails.") }
        return String(localized: "Neu aus deinen Mails: \(flights) Flüge, \(bookings) Buchungen (neu oder geändert).")
    }

    static func check(store: FlightStore, force: Bool = false, rescanDays: Int? = nil) async {
        // the manual check (force) also works when the automatic one is switched off
        guard enabled || force, OutlookAuth.shared.isConnected, !running else { return }
        // at most every 20 minutes – also after a failed attempt, so a mail the AI cannot read is not paid for on every launch
        let lastAttempt = UserDefaults.standard.object(forKey: "mailLastAttempt") as? Date
        if !force, let last = [lastCheck, lastAttempt].compactMap({ $0 }).max(), Date().timeIntervalSince(last) < 20 * 60 { return }
        running = true
        defer { running = false }
        var attempted: [String] = []

        let since = rescanDays.map { Date().addingTimeInterval(-Double($0) * 86400) }
            ?? (lastCheck ?? Date().addingTimeInterval(-7 * 86400)).addingTimeInterval(-10 * 60)
        do {
            let started = Date()
            let mails = try await OutlookMail.recentMails(since: since)
            // Don't send the same mail to the AI twice (overlap window, repeated checks)
            var seen = Set(UserDefaults.standard.stringArray(forKey: "processedMailIDs") ?? [])
            let relevant = MailAI.relevant(mails).filter { rescanDays != nil || !seen.contains($0.id) }
            guard !relevant.isEmpty else { lastCheck = started; return }
            // lastCheck and the processed list only move forward once the mails were really read (below)
            func markProcessed() {
                lastCheck = started
                seen.formUnion(relevant.map(\.id))
                let ordered = (UserDefaults.standard.stringArray(forKey: "processedMailIDs") ?? []) + relevant.map(\.id)
                UserDefaults.standard.set(Array(ordered.suffix(500)), forKey: "processedMailIDs")
                UserDefaults.standard.removeObject(forKey: "mailWatchError")
            }

            var candidates: [FlightCandidate]
            if AIClient.hasKey {
                attempted = relevant.map(\.id)
                UserDefaults.standard.set(started, forKey: "mailLastAttempt")
                let result = try await MailAI.extractAll(relevant) { _ in }
                if result.failedMails == 0 || giveUp(on: attempted) {
                    // everything read – or the same mails failed for the second time: they are not sent again
                    markProcessed()
                    if result.failedMails > 0 {
                        DiagLog.add("mail", "\(result.failedMails) Mails nicht lesbar, werden nicht erneut geschickt: \(result.failure ?? "")")
                    }
                } else {
                    // what could be read is used below; the batch gets one more try at the next check
                    seenFailure(AIClient.Failure(message: result.failure ?? String(localized: "KI-Fehler")))
                    DiagLog.add("mail", "\(result.failedMails) Mails nicht lesbar, ein weiterer Versuch folgt")
                }
                candidates = result.flights
                for b in result.bookings where BookingStore.shared.upsert(b) {
                    let title = b.cancelled ? String(localized: "\(b.kind.label) storniert") : String(localized: "Neue Buchung: \(b.kind.label)")
                    Notifier.post(id: "mail-booking-\(b.key)", title: title,
                                  body: "\(b.name), \(b.city) · \(Fmt.day(b.startDay))" + (b.kind == .hotel && b.nights > 0 ? String(localized: " · \(b.nights) Nächte") : ""))
                }
            } else {
                candidates = relevant.flatMap { m in
                    FlightTextParser.parse(m.subject + "\n" + m.text, source: m.subject, reference: m.received)
                }
                .filter(ImportView.isPlausible)
                markProcessed()
            }

            let stillBooked = Set(candidates.filter { !$0.cancelled }.map {
                FlightStore.normalizedNumber($0.number) + "|" + Fmt.apiDate.string(from: $0.date) })
            for c in candidates {
                if c.cancelled {
                    if var existing = store.flights.first(where: {
                        FlightStore.normalizedNumber($0.number) == FlightStore.normalizedNumber(c.number) && $0.date == Fmt.apiDate.string(from: c.date) }),
                       existing.normalizedStatus != .canceled {
                        existing.status = "Canceled"
                        store.update(existing)
                        Notifier.post(id: "mail-cancel-\(c.id)", title: String(localized: "✈️ \(c.number) storniert"),
                                      body: String(localized: "Laut einer neuen Mail wurde dein Flug am \(Fmt.day(c.date)) storniert."))
                    }
                    continue
                }
                guard !store.contains(number: c.number, date: c.date),
                      var flight = await ImportView.manualFlight(c) else { continue }
                let route = String(localized: "\(flight.number) \(flight.departure.displayCity) → \(flight.arrival.displayCity) am \(Fmt.day(c.date))")
                // Re-booking: same booking code, the old flight is no longer in the mail
                if let old = store.rebookedFlight(for: flight, stillBooked: stillBooked) {
                    let what = String(localized: "\(old.number) am \(Fmt.day(old.sortDate, old.departure.tz)) wurde umgebucht auf \(route)")
                    if autoAdd {
                        store.delete([old.id])
                        store.add(flight)
                        Notifier.post(id: "mail-rebook-\(c.id)", title: String(localized: "✈️ Flug umgebucht"), body: what + String(localized: ". In Awaymate ersetzt."))
                    } else {
                        flight.replacesID = old.id
                        if store.suggest(flight) {
                            Notifier.post(id: "mail-rebook-\(c.id)", title: String(localized: "✈️ Flug umgebucht?"), body: what + String(localized: ". Ersetzen?"),
                                          category: NotificationDelegate.newFlightCategory,
                                          userInfo: ["pendingID": flight.id.uuidString])
                        }
                    }
                    continue
                }
                if autoAdd {
                    store.add(flight)
                    Notifier.post(id: "mail-new-\(c.id)", title: String(localized: "✈️ Neuer Flug hinzugefügt"), body: route + ".")
                } else if store.suggest(flight) {
                    Notifier.post(id: "mail-new-\(c.id)", title: String(localized: "✈️ Neuer Flug in deinen Mails"),
                                  body: route + String(localized: ". Hinzufügen?"),
                                  category: NotificationDelegate.newFlightCategory,
                                  userInfo: ["pendingID": flight.id.uuidString])
                }
            }
        } catch {
            // Silent in the background; the next check tries again (lastCheck was not moved).
            seenFailure(error)
            DiagLog.add("mail", "FEHLER \(error.localizedDescription)")
            // An answer the AI got wrong costs money each time: after the second failure these mails are left alone.
            // Network trouble, overload and a bad key cost nothing and are simply tried again.
            if let f = error as? AIClient.Failure, !f.fatal, !f.retryable, !attempted.isEmpty, giveUp(on: attempted) {
                let ordered = (UserDefaults.standard.stringArray(forKey: "processedMailIDs") ?? []) + attempted
                UserDefaults.standard.set(Array(ordered.suffix(500)), forKey: "processedMailIDs")
                DiagLog.add("mail", "\(attempted.count) Mails zweimal nicht lesbar, werden nicht erneut geschickt")
            }
        }
    }

    /// Counts a failed attempt for these mails; true once every one of them has failed twice.
    private static func giveUp(on ids: [String]) -> Bool {
        var counts = UserDefaults.standard.dictionary(forKey: "mailFailures") as? [String: Int] ?? [:]
        for id in ids { counts[id, default: 0] += 1 }
        let done = ids.allSatisfy { (counts[$0] ?? 0) >= 2 }
        // keep the list small: only the mails of this attempt matter
        UserDefaults.standard.set(done ? [:] : counts.filter { ids.contains($0.key) }, forKey: "mailFailures")
        return done
    }
}
