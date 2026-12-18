import Foundation
import CryptoKit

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

    private struct SaveError: LocalizedError {
        var errorDescription: String? { PersistenceFailure.saveMessage }
    }

    /// The stretch of a very full mailbox that is still unread: the mails from `from` up to `until`.
    private struct Backlog { var from: Date; var until: Date; var rescan: Bool }
    private static var backlog: Backlog? {
        get {
            guard let stored = UserDefaults.standard.dictionary(forKey: "mailBacklog"),
                  let from = stored["from"] as? Date, let until = stored["until"] as? Date, from < until else { return nil }
            return Backlog(from: from, until: until, rescan: stored["rescan"] as? Bool ?? false)
        }
        set {
            guard let left = newValue, left.from < left.until else {
                UserDefaults.standard.removeObject(forKey: "mailBacklog")
                return
            }
            let stored: [String: Any] = ["from": left.from, "until": left.until, "rescan": left.rescan]
            UserDefaults.standard.set(stored, forKey: "mailBacklog")
        }
    }

    private static func cancellationID(_ key: String) -> String {
        "v1-" + SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Checksums of what newer mails called off while older ones are still unread: codes of cancelled stays and
    /// "number|day" of cancelled flights. The older stretches of a full mailbox are read after the newer ones, and
    /// a confirmation found there must not bring back what a later mail cancelled.
    private static var calledOff: Set<String> {
        get {
            let stored = UserDefaults.standard.stringArray(forKey: "mailCancelled") ?? []
            return Set(stored.map { $0.hasPrefix("v1-") ? $0 : cancellationID($0) })
        }
        set { UserDefaults.standard.set(Array(newValue.sorted().suffix(300)), forKey: "mailCancelled") }
    }

    /// Shown in the settings so a silently failing watcher is noticed.
    static var lastError: String? { UserDefaults.standard.string(forKey: "mailWatchError") }
    private static func seenFailure(_ e: Error) {
        UserDefaults.standard.set("\(Date().formatted(date: .abbreviated, time: .shortened)): \(e.localizedDescription)", forKey: "mailWatchError")
    }

    /// Manual check ("sync" button): reads the mails received since the last check and says what came of it.
    /// `rescanDays`: read the mails of the last days again, also the ones already processed (e.g. after deleting a flight by mistake).
    static func checkNow(store: FlightStore, rescanDays: Int? = nil) async -> String {
        guard MailBox.isConnected else {
            return String(localized: "Es ist kein Postfach verbunden. Verbinde es in den Einstellungen unter „E-Mail“.")
        }
        guard !running else { return String(localized: "Die Mails werden gerade schon geprüft.") }
        let flightsBefore = store.flights.count + store.pending.count
        let known = Dictionary(BookingStore.shared.bookings.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        await check(store: store, force: true, rescanDays: rescanDays)
        guard MailBox.isConnected else {
            return String(localized: "Es ist kein Postfach verbunden. Verbinde es in den Einstellungen unter „E-Mail“.")
        }
        if let error = lastError { return String(localized: "Die Mails konnten nicht geprüft werden: \(error)") }
        let flights = max(0, store.flights.count + store.pending.count - flightsBefore)
        let bookings = BookingStore.shared.bookings.filter { known[$0.id] != $0 }.count
        if flights == 0 && bookings == 0 { return String(localized: "Keine neuen Flüge oder Buchungen in deinen Mails.") }
        return String(localized: "Neu aus deinen Mails: \(flights) Flüge, \(bookings) Buchungen (neu oder geändert).")
    }

    /// `rounds: false` – only the new mails, not the older stretches of a full mailbox (the background refresh has
    /// some thirty seconds: a round started there is cut off, thrown away and paid for again).
    static func check(store: FlightStore, force: Bool = false, rescanDays: Int? = nil, rounds older: Bool = true) async {
        // the manual check (force) also works when the automatic one is switched off
        // not while the stored flights could not be read yet: every known flight would look new
        guard enabled || force, MailBox.isConnected, !running, !StoreLock.waiting else { return }
        // at most every 20 minutes – also after a failed attempt, so a mail the AI cannot read is not paid for on every launch
        // (sooner while older mails of a very full mailbox are still waiting to be read)
        let lastAttempt = UserDefaults.standard.object(forKey: "mailLastAttempt") as? Date
        let pause: TimeInterval = backlog == nil ? 20 * 60 : 3 * 60
        if !force, let last = [lastCheck, lastAttempt].compactMap({ $0 }).max(), Date().timeIntervalSince(last) < pause { return }
        running = true
        defer { running = false }

        let since = rescanDays.map { Date().addingTimeInterval(-Double($0) * 86400) }
            ?? (lastCheck ?? Date().addingTimeInterval(-7 * 86400)).addingTimeInterval(-10 * 60)
        let rescan = rescanDays != nil
        // (nothing older is waiting: what earlier mails called off need not be kept any longer)
        if backlog == nil, !calledOff.isEmpty { calledOff = [] }
        let first = await pass(store: store, since: since, before: nil, rescan: rescan, newest: true)
        // A very full mailbox is read newest first, as far as the reader gets. The older mails are not given up: the
        // stretch that is left is remembered and read in further rounds – one with every check, several when the
        // traveller asked for the check.
        // (a second more than where the reading stopped: mails of that very second are looked at again, and the
        // list of mails already read keeps them from being used twice)
        if let cut = first.cut {
            let known = backlog, stop = cut.addingTimeInterval(1)
            backlog = Backlog(from: min(known?.from ?? since, since), until: max(known?.until ?? stop, stop),
                              rescan: rescan || known?.rescan == true)
        }
        // (not while the newest mails are still open: the mailbox did not answer, or a mail is to be tried again)
        guard first.settled, older else { return }
        var rounds = force ? 4 : 1
        while rounds > 0, let left = backlog {
            rounds -= 1
            let more = await pass(store: store, since: left.from, before: left.until, rescan: left.rescan, newest: false)
            // not settled: the same stretch again next time
            guard more.settled else { break }
            // a round that got no further ends it – it must not go round in circles
            if let cut = more.cut, cut.addingTimeInterval(1) < left.until {
                backlog = Backlog(from: left.from, until: cut.addingTimeInterval(1), rescan: left.rescan)
                DiagLog.add("mail", "Ältere Mails nachgelesen bis \(cut.formatted(date: .abbreviated, time: .shortened)); weitere folgen")
            } else {
                backlog = nil
                DiagLog.add("mail", "Ältere Mails des vollen Postfachs sind nachgelesen")
            }
        }
    }

    /// A local pattern match is a suggestion, never authorization to add or replace a flight.
    static func prepare(_ c: FlightCandidate, automatic: Bool) async -> (flight: Flight, addAutomatically: Bool)? {
        if !c.aiVerified {
            guard c.airports.count == 2, c.airports.allSatisfy({ AirportLookup.knownInfo($0)?.located == true }) else { return nil }
        }
        guard let flight = await ImportView.manualFlight(c, forReview: !c.aiVerified) else { return nil }
        return (flight, automatic && c.aiVerified)
    }

    /// One reading of the mailbox: the mails between `since` and `before` (or now), and what comes of them.
    /// `newest`: this is the stretch up to now, so the time of the last check moves on with it.
    /// Result – settled: the mailbox answered and nothing in the stretch is left to be tried again.
    /// cut: the reading stopped at this time; older mails of the stretch are still unread.
    private static func pass(store: FlightStore, since: Date, before: Date?, rescan: Bool, newest: Bool) async -> (settled: Bool, cut: Date?) {
        var attempted: [String] = []
        var settled = false
        var cut: Date?
        let generation = MailBox.generation
        func checkMailbox() throws {
            guard !Task.isCancelled, generation == MailBox.generation else { throw CancellationError() }
        }
        do {
            let started = Date()
            let fetched = try await MailBox.recentMails(since: since, before: before)
            try checkMailbox()
            let mails = fetched.mails
            cut = fetched.cut
            // Don't send the same mail to the AI twice (overlap window, repeated checks)
            let seen = Set(UserDefaults.standard.stringArray(forKey: "processedMailIDs") ?? [])
            let relevant = MailAI.relevant(mails).filter { rescan || !seen.contains($0.id) }
            DiagLog.detail("mail", "\(mails.count) Mails geholt, \(relevant.count) davon neu und reiserelevant")
            guard !relevant.isEmpty else {
                if newest { lastCheck = started }
                UserDefaults.standard.removeObject(forKey: "mailWatchError")
                return (true, cut)
            }
            // Stage the checkpoint, including cancellation evidence, until every write has succeeded.
            let failuresBefore = PersistenceFailure.count
            let saveError = SaveError()
            var cancelled = calledOff
            var failed = Set<String>()
            var transient = false
            var failure: String?
            var candidates: [FlightCandidate]
            if AIClient.hasKey {
                attempted = relevant.map(\.id)
                UserDefaults.standard.set(started, forKey: "mailLastAttempt")
                let result = try await MailAI.extractAll(relevant) { _ in }
                try checkMailbox()
                failed = Set(result.failedIDs)
                transient = result.transient
                failure = result.failure
                candidates = result.flights
                for b in result.bookings {
                    let code = b.bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
                    if b.cancelled, code.count >= 4 { cancelled.insert(cancellationID(code)) }
                    // An older stretch, read after the newer mails: what is stored is the newer word. A confirmation
                    // from back then must not bring back a stay that was cancelled since, nor put the dates of
                    // before next to a stay that was moved since (same code and name, other dates).
                    if !newest, !b.cancelled, code.count >= 4 {
                        let since = BookingStore.shared.bookings.contains {
                            $0.kind == b.kind && !$0.cancelled && !$0.isSame(as: b) && $0.name.lowercased() == b.name.lowercased()
                                && $0.bookingReference.trimmingCharacters(in: .whitespaces).uppercased() == code
                        }
                        if cancelled.contains(cancellationID(code)) || since {
                            DiagLog.add("mail", "Ältere Mail zu einer seither geänderten oder stornierten Buchung übergangen")
                            continue
                        }
                    }
                    // a mail about a stay that is already there (a reminder, a receipt, an update) is no new booking
                    // (a stay kept as cancelled does not count: booked again, it is a new booking)
                    let known = BookingStore.shared.bookings.contains { $0.isSame(as: b) && !$0.cancelled }
                    // a later mail moved the stay to dates that no longer touch the old ones: it is the booking that
                    // is there already, with new dates
                    let moved = result.moved[b.id]
                    let shifted = !known && moved.map { BookingStore.shared.movedEntry(for: b, at: $0) != nil } == true
                    let changed = BookingStore.shared.upsert(b, moved: moved)
                    guard failuresBefore == PersistenceFailure.count else { throw saveError }
                    guard changed else { continue }
                    if known && !b.cancelled {
                        DiagLog.add("mail", "Bestehende Buchung ergänzt: \(b.kind.label)")
                        continue
                    }
                    // a cancellation that leaves the stay in place: another booking code is known for the same dates
                    // (booked anew before the old booking was cancelled)
                    let lives = b.cancelled && BookingStore.shared.bookings.contains { $0.isSame(as: b) && !$0.cancelled }
                    let title = b.cancelled ? String(localized: "\(b.kind.label) storniert")
                        : shifted ? String(localized: "Buchung geändert: \(b.kind.label)") : String(localized: "Neue Buchung: \(b.kind.label)")
                    // the same booking always gets the same notification, so a second mail replaces it instead of
                    // adding one more; the id is a checksum and says nothing about the booking itself
                    let id = SHA256.hash(data: Data(b.key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
                    var bodyText = "\(b.name), \(b.city) · \(Fmt.day(b.startDay))"
                    if b.kind == .hotel && b.nights > 0 { bodyText += String(localized: " · \(b.nights) Nächte") }
                    if lives { bodyText += String(localized: " · Bleibt eingetragen – für denselben Zeitraum gibt es eine Buchung mit anderem Code.") }
                    Notifier.post(id: "mail-booking-\(id)", title: title, body: bodyText)
                }
            } else {
                candidates = relevant.flatMap { m in
                    FlightTextParser.parse(m.subject + "\n" + m.text, source: m.subject, reference: m.received)
                }
                .filter(ImportView.isPlausible)
            }

            let stillBooked = Set(candidates.filter { !$0.cancelled }.map {
                FlightStore.normalizedNumber($0.number) + "|" + Fmt.apiDate.string(from: $0.date) })
            for c in candidates {
                try checkMailbox()
                guard failuresBefore == PersistenceFailure.count else { throw saveError }
                let flightKey = FlightStore.normalizedNumber(c.number) + "|" + Fmt.apiDate.string(from: c.date)
                if c.cancelled {
                    cancelled.insert(cancellationID(flightKey))
                    if var existing = store.flights.first(where: {
                        FlightStore.normalizedNumber($0.number) == FlightStore.normalizedNumber(c.number) && $0.date == Fmt.apiDate.string(from: c.date) }),
                       existing.normalizedStatus != .canceled {
                        // Anyone can write "your flight is cancelled". Only a mail that names the booking's own code
                        // changes the flight; any other one is passed on as a hint and the flight stays as it is.
                        let code = (c.bookingReference ?? "").trimmingCharacters(in: .whitespaces).uppercased()
                        let inNotes = existing.notes.uppercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { $0 == code }
                        let stored = (existing.bookingReference ?? "").trimmingCharacters(in: .whitespaces).uppercased()
                        if code.count >= 5, stored == code || (stored.isEmpty && inNotes) {
                            existing.status = "Canceled"
                            // said here, with what the mail says – the push server does not announce it again
                            guard store.update(existing) else { throw saveError }
                            PushClient.noteToldCancelled(existing.id)
                            Notifier.cancelReminders(for: existing)
                            Notifier.post(id: "mail-cancel-\(c.id)", title: String(localized: "✈️ \(c.number) storniert"),
                                          body: String(localized: "Laut einer neuen Mail wurde dein Flug am \(Fmt.day(c.date)) storniert."))
                        } else {
                            // a flight added by hand or from the calendar carries no code: then the mail may well be
                            // right, the app just cannot tell – and must not claim the mail lacks the code
                            let day = Fmt.day(c.date)
                            let body = code.count >= 5 && stored.isEmpty
                                ? String(localized: "Eine Mail meldet, dein Flug am \(day) sei storniert. Awaymate kennt den Buchungscode dieses Flugs nicht und kann es nicht prüfen – schau direkt bei der Airline nach.")
                                : String(localized: "Eine Mail meldet, dein Flug am \(day) sei storniert. Sie nennt deinen Buchungscode nicht – prüfe es direkt bei der Airline.")
                            Notifier.post(id: "mail-cancel-\(c.id)", title: String(localized: "✈️ \(c.number): Storno-Mail prüfen"), body: body)
                        }
                    }
                    continue
                }
                // a flight the owner deleted stays deleted, whatever a later mail about it says – unless the owner
                // asks to read the mails again, which is the way to get a flight back that was deleted by mistake
                guard rescan || !FlightStore.dismissed.contains(FlightStore.dismissKey(c.number, Fmt.apiDate.string(from: c.date))),
                      !store.contains(number: c.number, date: c.date),
                      newest || !cancelled.contains(cancellationID(flightKey)),          // (cancelled by a newer mail, see `calledOff`)
                      let prepared = await prepare(c, automatic: autoAdd) else { continue }
                var flight = prepared.flight
                try checkMailbox()
                guard !store.contains(number: c.number, date: c.date),
                      rescan || !FlightStore.dismissed.contains(FlightStore.dismissKey(c.number, Fmt.apiDate.string(from: c.date))) else { continue }
                let route = String(localized: "\(flight.number) \(flight.departure.displayCity) → \(flight.arrival.displayCity) am \(Fmt.day(c.date))")
                // Re-booking: same booking code, the old flight is no longer in the mail
                if let old = store.rebookedFlight(for: flight, stillBooked: stillBooked) {
                    // In an older stretch it is the other way round: the stored flight is what a newer mail booked
                    // instead of this one. It stays, and the flight of before is not added again.
                    if !newest {
                        DiagLog.add("mail", "Ältere Mail zu einem seither umgebuchten Flug übergangen (\(old.number) bleibt)")
                        continue
                    }
                    let what = String(localized: "\(old.number) am \(Fmt.day(old.sortDate, old.departure.tz)) wurde umgebucht auf \(route)")
                    if prepared.addAutomatically {
                        guard store.rebook(flight, replacing: old.id) else { throw saveError }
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
                if prepared.addAutomatically {
                    guard store.add(flight) else { throw saveError }
                    Notifier.post(id: "mail-new-\(c.id)", title: String(localized: "✈️ Neuer Flug hinzugefügt"), body: route + ".")
                } else if store.suggest(flight) {
                    Notifier.post(id: "mail-new-\(c.id)", title: String(localized: "✈️ Neuer Flug in deinen Mails"),
                                  body: route + String(localized: ". Hinzufügen?"),
                                  category: NotificationDelegate.newFlightCategory,
                                  userInfo: ["pendingID": flight.id.uuidString])
                }
            }
            try checkMailbox()
            guard failuresBefore == PersistenceFailure.count else { throw saveError }
            // A permanently unreadable mail gets one retry. Transient failures are never counted against it.
            if !transient, !failed.isEmpty {
                let exhausted = twiceFailed(Array(failed))
                failed.subtract(exhausted)
            }
            let done = relevant.map(\.id).filter { !failed.contains($0) }
            guard commit(done, checked: newest && failed.isEmpty ? started : nil, failuresBefore: failuresBefore)
            else { throw saveError }
            calledOff = cancelled
            settled = failed.isEmpty
            if settled {
                UserDefaults.standard.removeObject(forKey: "mailWatchError")
            } else {
                seenFailure(AIClient.Failure(message: failure ?? String(localized: "KI-Fehler")))
                DiagLog.add("mail", "\(failed.count) Mails nicht lesbar")
            }
        } catch {
            guard !Task.isCancelled, generation == MailBox.generation else { return (false, nil) }
            // Silent in the background; the next check tries again (lastCheck was not moved).
            seenFailure(error)
            if error is SaveError { return (false, nil) }
            DiagLog.add("mail", "FEHLER \(type(of: error))")
            // An answer the AI got wrong costs money each time: after the second failure these mails are left alone.
            // Network trouble, overload and a bad key cost nothing and are simply tried again.
            if let f = error as? AIClient.Failure, !f.fatal, !f.retryable {
                let given = twiceFailed(attempted)
                commit(given, checked: nil, failuresBefore: PersistenceFailure.count)
                // every mail of the stretch that was still open is given up: the stretch is done with. Otherwise a
                // "read again" would send the same mails round after round and never get to the older ones.
                if !attempted.isEmpty, Set(given).isSuperset(of: attempted) { settled = true }
            }
        }
        return (settled, cut)
    }

    /// A failed save leaves both the timestamp and the processed IDs unchanged for the next pass.
    @discardableResult
    static func commit(_ ids: [String], checked: Date?, failuresBefore: Int, defaults: UserDefaults = .standard) -> Bool {
        guard PersistenceFailure.count == failuresBefore else { return false }
        if !ids.isEmpty {
            let ordered = (defaults.stringArray(forKey: "processedMailIDs") ?? []) + ids
            defaults.set(Array(ordered.suffix(500)), forKey: "processedMailIDs")
        }
        if let checked { defaults.set(checked, forKey: "lastMailCheck") }
        return true
    }

    /// Counts a failed attempt for each of these mails and returns the ones that have now failed twice.
    private static func twiceFailed(_ ids: [String]) -> [String] {
        var counts = UserDefaults.standard.dictionary(forKey: "mailFailures") as? [String: Int] ?? [:]
        for id in ids { counts[id, default: 0] += 1 }
        let out = ids.filter { (counts[$0] ?? 0) >= 2 }
        for id in out { counts[id] = nil }
        if counts.count > 300 { counts = [:] }
        UserDefaults.standard.set(counts, forKey: "mailFailures")
        if !out.isEmpty { DiagLog.add("mail", "\(out.count) Mails zweimal nicht lesbar, werden nicht erneut geschickt") }
        return out
    }
}
