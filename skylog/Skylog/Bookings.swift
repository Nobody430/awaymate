import Foundation
import Observation

/// Hotel, rental car, train … found in mails (or added by hand).
struct TravelBooking: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case hotel, car, train, bus, ferry, activity, other
        var label: String {
            switch self {
            case .hotel: String(localized: "Unterkunft")
            case .car: String(localized: "Mietwagen")
            case .train: String(localized: "Zug")
            case .bus: String(localized: "Bus")
            case .ferry: String(localized: "Fähre")
            case .activity: String(localized: "Aktivität")
            case .other: String(localized: "Buchung")
            }
        }
        var icon: String {
            switch self {
            case .hotel: "bed.double"
            case .car: "car"
            case .train: "tram"
            case .bus: "bus"
            case .ferry: "ferry"
            case .activity: "ticket"
            case .other: "doc.text"
            }
        }
    }

    var id = UUID()
    var kind: Kind
    var name: String
    var city: String
    var address: String = ""
    var start: Date
    var end: Date
    var bookingReference: String = ""
    var provider: String = ""
    var cancelled = false
    /// Last change on any device (for the sync between devices)
    var modified: Date? = nil
    /// Link to manage the booking (entered by hand; otherwise derived from the provider)
    var manageURL: String? = nil
    /// How to get in: door code, key box, a note from the host. Only for the traveller, never on the shared page.
    var access: String? = nil
    /// An access note an assistant stored through the connector, locked for the owner's devices. The phone opens it
    /// at its next sync, moves it to `access` and removes this.
    var accessSealed: String? = nil
    /// A night in the camper, logged where it was spent: "site" (campsite), "pitch" (camper pitch) or "wild".
    var camp: String? = nil
    var lat: Double? = nil
    var lon: Double? = nil
    /// Country of the place (ISO code), known for nights logged from the phone's position.
    var country: String? = nil
    var note: String? = nil
    /// The drive here from the place before, as the map routes it.
    var driveKm: Double? = nil
    var driveMinutes: Int? = nil

    /// The place is known well enough to hand to a driver or a map: an address, or the logged position.
    var hasPlace: Bool { !address.isEmpty || (lat != nil && lon != nil) }
    var symbol: String { camp != nil ? "tent" : kind.icon }

    // Bookings are calendar days ("14 Nov"), stored as midnight in the time zone of the device that created them.
    // Read in another time zone that instant is the evening before – after flying west every stay slipped by a day.
    // The day is therefore taken 12 h later in UTC, which gives the intended date for any time zone.
    static func dayIndex(_ d: Date) -> Int { Int(floor((d.timeIntervalSince1970 + 12 * 3600) / 86400)) }
    /// Start of that calendar day in the device's current time zone (for display, date pickers and sorting).
    static func localDay(_ d: Date) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = utc.dateComponents([.year, .month, .day], from: d.addingTimeInterval(12 * 3600))
        var local = Calendar(identifier: .gregorian)
        local.timeZone = .current
        return local.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? d
    }
    var startDay: Date { Self.localDay(start) }
    var endDay: Date { Self.localDay(end) }
    /// The calendar day a date picker or "today" means in the device's time zone, stored as that date at midnight UTC:
    /// the form every reader (dayIndex, the server) understands in any time zone. Midnight of the device's own zone
    /// was read a day early east of UTC+12 (New Zealand in summer, Samoa, Tonga).
    static func stored(day local: Date) -> Date {
        var here = Calendar(identifier: .gregorian)
        here.timeZone = .current
        let c = here.dateComponents([.year, .month, .day], from: local)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        return utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? local
    }

    var key: String { kind.rawValue + "|" + (bookingReference.isEmpty ? name.lowercased() : bookingReference.uppercased()) + "|" + Fmt.apiDate.string(from: startDay) }
    var nights: Int { max(0, Self.dayIndex(end) - Self.dayIndex(start)) }

    private var plainName: String { name.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// The same booking seen again (another mail about it, or a re-import).
    /// - Same booking code, and the dates touch: a changed stay overlaps its old dates, while the outbound and return
    ///   train under one code – or two hotels under one itinerary number – lie on different days and stay two entries.
    /// - Or the same name in the same place with a check-in at most a day apart: mails about one stay differ, one
    ///   has the code, the other the city.
    func isSame(as other: TravelBooking) -> Bool {
        // nights logged by hand at a position are never the same as another entry: two free nights in one town
        // carry the same name and neighbouring dates and are still two places
        if camp != nil || other.camp != nil { return id == other.id }
        guard kind == other.kind else { return false }
        let a = Self.dayIndex(start), b = Self.dayIndex(other.start)
        let near = abs(a - b) <= 1
        if !bookingReference.isEmpty, bookingReference.uppercased() == other.bookingReference.uppercased() {
            // two differently named things under one itinerary number, or a ride there and one back: only the
            // very same day makes them one entry
            let otherName = !plainName.isEmpty && !other.plainName.isEmpty && plainName != other.plainName
            // (a rental car is one car under one code, whatever the mail calls it: one names the company, the next
            // the station where it is picked up. Named apart, the same rental stood in the trip twice.)
            if (otherName && kind != .car) || ![.hotel, .car].contains(kind) { return a == b }
            // a stay: the dates slipped by a day, or it was changed and still overlaps its old dates.
            // Back to back (out on the 13th, in on the 13th) is two stays.
            let overlap = max(a, b) < min(Self.dayIndex(end), Self.dayIndex(other.end))
            return a == b || overlap || (near && nights == other.nights)
        }
        let c = city.lowercased(), d = other.city.lowercased()
        // a stay with the very same check-in and check-out in the same place, whose names share a telling word:
        // one mail carries the listing's original title, another a translated one. Two different codes stay two stays.
        if kind == .hotel, a == b, Self.dayIndex(end) == Self.dayIndex(other.end), !c.isEmpty, c == d,
           bookingReference.isEmpty || other.bookingReference.isEmpty,
           !nameWords.isDisjoint(with: other.nameWords) { return true }
        // Two different booking codes are two bookings: two nights booked one after the other, a stay booked anew
        // with other dates, a ticket out and one back. The one exception is a stay with the very same nights – a
        // hotel's own number next to the portal's (what upsert does with the second code is described there).
        let mine = bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
        let theirs = other.bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
        if !mine.isEmpty, !theirs.isEmpty, mine != theirs {
            let sameNights = a == b && Self.dayIndex(end) == Self.dayIndex(other.end)
            if !sameNights || ![.hotel, .car].contains(kind) { return false }
        }
        guard near, !plainName.isEmpty, plainName == other.plainName else { return false }
        return c.isEmpty || d.isEmpty || c.contains(d) || d.contains(c)
    }

    /// Mail can describe a changed booking. During automatic cleanup, conflicting dates
    /// are not proof that either version may be deleted on all devices.
    func canFoldDuplicate(_ other: TravelBooking) -> Bool {
        cancelled == other.cancelled && Self.dayIndex(start) == Self.dayIndex(other.start)
            && Self.dayIndex(end) == Self.dayIndex(other.end) && isSame(as: other)
    }

    /// The words of the name that tell one place from another: no short words, no "hotel", not the city itself.
    private var nameWords: Set<String> {
        let common: Set<String> = ["hotel", "hostel", "apartment", "apartments", "apartamento", "apartamentos", "appartement",
                                   "wohnung", "suites", "suite", "resort", "residence", "studio", "house", "rooms", "center", "centre", "centro"]
        let cityWords = Set(city.lowercased().split { !$0.isLetter }.map(String.init))
        return Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .filter { $0.count >= 5 && !common.contains($0) && !cityWords.contains($0) })
    }

    /// Preserve only the original value under its original ID until the keychain has taken it.
    /// A replacement typed during migration must never become a new plaintext file entry.
    func forFile(legacy: [UUID: String]) -> TravelBooking {
        var copy = self
        copy.access = (access ?? "").isEmpty ? nil : legacy[id]
        return copy
    }

    /// Takes over what the other entry knows and this one does not (code, city, address, provider, link).
    mutating func fill(from other: TravelBooking) {
        if bookingReference.isEmpty { bookingReference = other.bookingReference }
        if city.isEmpty { city = other.city }
        if address.isEmpty { address = other.address }
        if provider.isEmpty { provider = other.provider }
        if manageURL == nil { manageURL = other.manageURL }
        if (access ?? "").isEmpty { access = other.access }
    }
}

@MainActor
@Observable
final class BookingStore {
    static let shared = BookingStore()
    private(set) var bookings: [TravelBooking] = []
    private let file: URL
    /// Stays removed in this run of the app (deleted, cancelled, merged, gone with a sync): only their door codes leave
    /// the keychain. A list that is empty because the file could not be read removes nothing there.
    @ObservationIgnored private var removedIDs: Set<UUID> = []
    /// Codes the keychain did not take yet: kept in memory only (never in the file) and written again at each chance.
    /// The keychain's older value must not push them aside meanwhile.
    private(set) var unsavedCodes: Set<UUID> = []
    /// Stays whose door code was typed, taken over or removed on this device in this run and has not reached the
    /// keychain yet. Only these are written or removed there: a code that is merely missing or older in memory
    /// (not read yet, changed on another device) must never overwrite or delete what the keychain holds.
    @ObservationIgnored private var changedCodes: Set<UUID> = []
    /// Codes removed here whose keychain entry could not be deleted yet (kept across starts, so it is not taken back)
    private var deletePending: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "accessDeletePending") ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: "accessDeletePending") }
    }

    /// Other booking codes that mails named for the very same stay (same place, same nights), by the stay's id. Kept
    /// on this device only. Such a mail changes nothing in the stay (see upsert) – but if the stored code is
    /// cancelled later, the stay was booked anew and lives on under the code noted here.
    private static var otherCodes: [String: [String]] {
        get { UserDefaults.standard.dictionary(forKey: "bookingOtherCodes") as? [String: [String]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "bookingOtherCodes") }
    }

    /// When the newest change notice that spoke for a stay was received, by the stay's id – also a notice that
    /// changed nothing because the stay stood on its dates already (`modified` does not move then). Kept on this
    /// device only. An older notice that is read after it must not move the stay (see `movedEntry`).
    private static var heard: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "bookingHeard") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "bookingHeard") }
    }

    private func noteHeard(_ when: Date, for id: UUID) {
        let here = Set(bookings.map { $0.id.uuidString })
        var all = Self.heard.filter { here.contains($0.key) }
        all[id.uuidString] = max(all[id.uuidString] ?? 0, when.timeIntervalSince1970)
        if all != Self.heard { Self.heard = all }
    }

    private func noteOtherCode(_ code: String, for id: UUID) {
        let here = Set(bookings.map { $0.id.uuidString })
        var others = Self.otherCodes.filter { here.contains($0.key) }
        var list: [String] = others[id.uuidString] ?? []
        if !list.contains(code) { list.append(code) }
        if list.count > 3 { list = Array(list.suffix(3)) }
        others[id.uuidString] = list
        if others != Self.otherCodes { Self.otherCodes = others }
    }

    init(file: URL = URL.documentsDirectory.appending(path: "bookings.json")) {
        self.file = file
        load()
    }

    private func load() {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let loaded = SafeFile.load([TravelBooking].self, from: file, decoder: d)
        writable = loaded.writable
        locked = loaded.locked
        bookings = loaded.value ?? []
        // a file written by an older build still holds door codes: move them over and write the file without them
        legacyCodes = Self.legacyValues(in: bookings)
        // The codes first: the file never holds them, and folding duplicates saves – a save must see the codes that
        // exist, or it would take "not in memory" for "removed".
        takeAccessFromVault()
        keepAccessInVault()
        if !legacyCodes.isEmpty { _ = removeMigratedCodes() }
        _ = mergeDuplicates()
    }

    /// The file is there but could not be read yet (phone not unlocked since it was switched on)
    @ObservationIgnored private(set) var locked = false

    /// Reads the file again once that is possible (see StoreLock).
    func reloadIfLocked() {
        guard locked else { return }
        load()
    }

    /// Brings door codes in from the keychain: what another of the owner's devices stored or changed, and what it removed.
    /// Returns true when something changed.
    @discardableResult
    private func takeAccessFromVault() -> Bool {
        var known = AccessVault.known, changed = false
        for i in bookings.indices {
            let id = bookings[i].id, key = id.uuidString, local = bookings[i].access ?? ""
            // a change made here that is still on its way into the keychain wins over the keychain's older value
            if unsavedCodes.contains(id) || changedCodes.contains(id) || deletePending.contains(key) { continue }
            let (found, sure) = AccessVault.read(id)
            guard sure else { continue }        // keychain not readable right now: conclude nothing
            if let kept = found, !kept.isEmpty {
                if kept != local { bookings[i].access = kept; changed = true }
                known.insert(key)
            } else if known.contains(key) {
                if !local.isEmpty { bookings[i].access = nil; changed = true }
                known.remove(key)
            }
        }
        AccessVault.known = known
        return changed
    }

    /// Writes the door codes of this device into the keychain and removes those that were deleted here.
    private func keepAccessInVault() {
        // a file that could not be read leaves the keychain alone entirely
        guard writable else { return }
        let previousDeletes = deletePending
        var known = AccessVault.known, pendingDelete = previousDeletes
        var unsaved: Set<UUID> = []
        let remove = { (id: UUID) in
            if AccessVault.set(nil, for: id) { pendingDelete.remove(id.uuidString) } else { pendingDelete.insert(id.uuidString) }
        }
        for b in bookings {
            let key = b.id.uuidString, text = b.access ?? ""
            let changedHere = changedCodes.contains(b.id) || unsavedCodes.contains(b.id)
            if text.isEmpty {
                // only a code that was removed on this device leaves the keychain – never one that is just not in
                // memory (not read yet, or stored by another device a moment ago)
                guard changedHere || pendingDelete.contains(key) else { continue }
                known.remove(key)
                remove(b.id)
                if !pendingDelete.contains(key) { changedCodes.remove(b.id) }
            } else {
                pendingDelete.remove(key)
                let (inVault, sure) = AccessVault.read(b.id)
                if inVault == text {
                    // only an entry the keychain really holds is "known": a later missing entry then means it was
                    // removed on another device
                    known.insert(key)
                    changedCodes.remove(b.id)
                } else if changedHere || (sure && inVault == nil && !known.contains(key)) {
                    // changed on this device – or one that never got in (it must not count as removed and get lost)
                    if AccessVault.set(text, for: b.id) { known.insert(key); changedCodes.remove(b.id) } else { unsaved.insert(b.id) }
                }
                // otherwise the keychain holds what another device stored since: that stays, and this device takes
                // it over the next time it reads the keychain
            }
        }
        // only stays that were really removed in this run take their code out of the keychain
        let here = Set(bookings.map(\.id))
        for id in removedIDs where !here.contains(id) {
            remove(id)
            known.remove(id.uuidString)
        }
        for key in pendingDelete where UUID(uuidString: key).map({ !here.contains($0) && !removedIDs.contains($0) }) == true {
            if let id = UUID(uuidString: key) { remove(id) }
        }
        removedIDs = removedIDs.filter { !here.contains($0) && pendingDelete.contains($0.uuidString) }
        AccessVault.known = known
        deletePending = pendingDelete
        if !unsaved.isSubset(of: unsavedCodes) || !pendingDelete.isSubset(of: previousDeletes) {
            PersistenceFailure.report(PersistenceFailure.keychainMessage)
        }
        if unsaved != unsavedCodes { unsavedCodes = unsaved }
    }

    /// Before a sync and when the app comes to the front: look what the keychain brought from other devices.
    func refreshAccess() {
        // a code the keychain did not take yet (or a removal it refused) is tried again each time the app comes to the front
        let waiting = !unsavedCodes.isEmpty || !deletePending.isEmpty || !legacyCodes.isEmpty
        if takeAccessFromVault() || waiting {
            keepAccessInVault()
            if !legacyCodes.isEmpty { _ = removeMigratedCodes() }
        }
    }

    /// Folds entries of the same booking into one (older versions imported a stay twice when two mails
    /// described it differently, or when the phone had changed time zone in between).
    private func mergeDuplicates() -> Bool {
        var kept: [TravelBooking] = []
        var removed: [UUID] = []
        // Keep the ID holding a door code: moving it would require a second keychain write.
        let ordered = bookings.sorted {
            let first = !($0.access ?? "").isEmpty, second = !($1.access ?? "").isEmpty
            if first != second { return first }
            if $0.bookingReference.isEmpty != $1.bookingReference.isEmpty { return !$0.bookingReference.isEmpty }
            return ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast)
        }
        for b in ordered {
            if let i = kept.firstIndex(where: { $0.canFoldDuplicate(b) }) {
                // Never delete the only copy of a code or a pending suggestion. In particular, don't
                // move a legacy code onto a different ID while the keychain cannot confirm it.
                let (stored, sure) = AccessVault.read(b.id)
                if !sure || (stored != nil && stored != b.access) {
                    kept.append(b)
                    continue
                }
                if let code = b.access, !code.isEmpty, AccessVault.get(kept[i].id) != code {
                    kept.append(b)
                    continue
                }
                if let sealed = b.accessSealed, kept[i].accessSealed != sealed {
                    kept.append(b)
                    continue
                }
                let before = kept[i]
                kept[i].fill(from: b)
                if kept[i] != before { kept[i].modified = Date() }
                if b.id != kept[i].id { removed.append(b.id) }
            } else {
                kept.append(b)
            }
        }
        guard kept.count < bookings.count else { return true }
        guard save(kept.sorted { $0.start < $1.start }) else { return false }
        DeviceSync.noteDeleted(removed)
        return true
    }

    @ObservationIgnored private var writable = true
    /// The bookings file on disk still holds door codes from an older build (see save)
    @ObservationIgnored private var legacyCodes: [UUID: String] = [:]

    /// Stays the traveller is in today – the one checked into today first.
    var staysNow: [TravelBooking] {
        let now = Date()
        let today = Int(floor((now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: now))) / 86400))
        return bookings.filter {
            $0.kind == .hotel && !$0.cancelled && TravelBooking.dayIndex($0.start) <= today && today <= TravelBooking.dayIndex($0.end)
        }.sorted { $0.start > $1.start }
    }

    private static func legacyValues(in records: [TravelBooking]) -> [UUID: String] {
        var legacy: [UUID: String] = [:]
        for record in records {
            if let code = record.access, !code.isEmpty { legacy[record.id] = code }
        }
        return legacy
    }

    private func write(_ records: [TravelBooking]) -> Bool {
        guard writable else { PersistenceFailure.report(); return false }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        do {
            try e.encode(records).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            legacyCodes = Self.legacyValues(in: records)
            return true
        } catch {
            PersistenceFailure.report()
            return false
        }
    }

    /// Retry on foreground while any legacy codes remain. A blocked keychain never authorises adding
    /// a new value to the file. A failed cleanup leaves the original map intact for the next attempt.
    private func removeMigratedCodes() -> Bool {
        var pending = legacyCodes
        for b in bookings where pending[b.id] != nil {
            if (b.access ?? "").isEmpty || AccessVault.get(b.id) == b.access { pending[b.id] = nil }
        }
        guard pending != legacyCodes else { return true }
        return write(bookings.map { $0.forFile(legacy: pending) })
    }

    /// Persist the proposed snapshot before changing UI state, removing codes or scheduling any work.
    private func save(_ next: [TravelBooking]) -> Bool {
        guard write(next.map({ $0.forFile(legacy: legacyCodes) })) else { return false }
        let before = Dictionary(bookings.map { ($0.id, $0.access ?? "") }, uniquingKeysWith: { a, _ in a })
        removedIDs.formUnion(Set(before.keys).subtracting(next.map(\.id)))
        for b in next where (b.access ?? "") != (before[b.id] ?? "") { changedCodes.insert(b.id) }
        bookings = next
        keepAccessInVault()
        if !legacyCodes.isEmpty { _ = removeMigratedCodes() }
        if !unsavedCodes.isEmpty {
            DiagLog.add("schluesselbund", "Zugangshinweis noch nicht im Schlüsselbund bestätigt – wird wiederholt")
        }
        HotelRoute.replan()
        return true
    }

    /// What a mail says about the way in never counts by itself: it waits on the stay, locked, as a proposal until
    /// the owner has seen it there and said yes – like a note an assistant stored. Anyone can send a mail.
    /// Not offered: what the stay holds already, what is waiting already, what the owner decided about before.
    /// A stay that is new here starts without any way in, whatever the mail said.
    private func offer(_ text: String?, to stay: inout TravelBooking, isNew: Bool) {
        let offered = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !offered.isEmpty, offered != (stay.access ?? "") else { return }
        if !isNew {
            if AccessSeal.wasDecided(mailText: offered, for: stay.id) { return }
            // One note waits at a time. A mail's newer word takes the place of a mail's older one; what an assistant
            // stored, or what this device cannot open, is not pushed aside by a mail.
            if let waiting = stay.accessSealed {
                guard let note = AccessSeal.read(waiting), note.origin == .mail, note.text != offered else { return }
            }
        }
        guard let sealed = AccessSeal.sealFromMail(offered) else {
            PersistenceFailure.report(PersistenceFailure.keychainMessage)
            DiagLog.add("mail", "Zugangshinweis aus einer Mail nicht vorgemerkt: der Schlüsselbund ist gerade nicht verfügbar")
            return
        }
        stay.accessSealed = sealed
    }

    /// Only a proposal that reached disk can supersede its predecessor or trigger a notification.
    private func announceOffer(_ stay: TravelBooking, replacing old: String?) {
        guard let sealed = stay.accessSealed, sealed != old else { return }
        if let old { AccessSeal.handled(old) }
        AccessSeal.unsent(sealed)
        if AccessSeal.announce(sealed) {
            Notifier.post(id: "access-\(stay.id.uuidString)", title: String(localized: "Zugangshinweis prüfen"),
                          body: AccessSeal.notice(.mail, stay: stay.name))
        }
    }

    /// The stored entry a change notice moved to dates that no longer touch its old ones (then nothing counts as
    /// "the same" any more): the notice names the booking's own code, and exactly one entry carries that code and
    /// name. With several – two stays in one house, the ride out and back – none is taken.
    /// `when`: when that notice was received. It only counts when it is newer than what is stored (a change mail
    /// that is read late, after a newer one, must not move the stay back), and when the new dates lie clear of the
    /// old ones: back to back is a second stay, not a move.
    func movedEntry(for b: TravelBooking, at when: Date) -> Int? {
        let code = b.bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
        guard code.count >= 4, !b.cancelled, b.camp == nil else { return nil }
        let name = b.name.lowercased()
        let old = bookings.indices.filter { i in
            bookings[i].kind == b.kind && !bookings[i].cancelled && bookings[i].camp == nil
                && bookings[i].bookingReference.trimmingCharacters(in: .whitespaces).uppercased() == code
                && bookings[i].name.lowercased() == name
        }
        guard old.count == 1 else { return nil }
        let was = bookings[old[0]]
        // newer than what is stored, and newer than the last notice that confirmed the dates the stay stands on
        let spoken = Date(timeIntervalSince1970: Self.heard[was.id.uuidString] ?? 0)
        guard max(was.modified ?? .distantPast, spoken) < when else { return nil }
        let apart = TravelBooking.dayIndex(b.start) > TravelBooking.dayIndex(was.end)
            || TravelBooking.dayIndex(b.end) < TravelBooking.dayIndex(was.start)
        return apart ? old[0] : nil
    }

    /// Adds or updates (same booking reference/name + start date). Cancelled bookings remove an existing entry.
    /// `moved`: a mail called these dates a change of the booking, and when it was received (see `movedEntry`).
    @discardableResult
    func upsert(_ b: TravelBooking, moved: Date? = nil) -> Bool {
        var bookings = self.bookings
        let code = b.bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
        if b.cancelled {
            let before = bookings.count
            // Only a cancellation that names the booking's own code removes it: anyone can write "your stay at
            // hotel X is cancelled", but not with the right code.
            let hit: (TravelBooking) -> Bool = { $0.isSame(as: b) && code.count >= 4 && $0.bookingReference.trimmingCharacters(in: .whitespaces).uppercased() == code }
            // A stay that carries a door code is never deleted by a mail: it is marked as cancelled and keeps its
            // code, so a forged cancellation can at worst grey out a stay, never lose the way in.
            let protected = Set(bookings.filter { stay in
                guard hit(stay) else { return false }
                if !(stay.access ?? "").isEmpty || stay.accessSealed != nil { return true }
                let (code, sure) = AccessVault.read(stay.id)
                return !sure || code != nil
            }.map(\.id))
            let keep: (TravelBooking) -> Bool = { hit($0) && protected.contains($0.id) }
            // Booked anew before the old booking was cancelled (a better rate, another portal): the new confirmation
            // named the same nights under another code and was noted. The cancellation then ends the old booking,
            // not the stay – it lives on under the new code.
            var others = Self.otherCodes
            var rebooked = false
            for i in bookings.indices where hit(bookings[i]) && !bookings[i].cancelled {
                let key = bookings[i].id.uuidString
                guard let next = others[key]?.last else { continue }
                bookings[i].bookingReference = next
                bookings[i].modified = Date()
                others[key] = nil
                rebooked = true
            }
            var marked = false
            for i in bookings.indices where keep(bookings[i]) && !bookings[i].cancelled {
                bookings[i].cancelled = true
                bookings[i].modified = Date()
                marked = true
            }
            let gone = bookings.filter { hit($0) && !keep($0) }
            bookings.removeAll { hit($0) && !keep($0) }
            guard bookings.count != before || marked || rebooked, save(bookings) else { return false }
            if rebooked {
                Self.otherCodes = others
                DiagLog.add("mail", "Storno für den alten Buchungscode: Aufenthalt läuft unter dem neuen Code weiter")
            }
            DeviceSync.noteDeleted(gone.map(\.id))
            if marked || rebooked { DeviceSync.scheduleSync() }
            return true
        }
        var match = bookings.firstIndex(where: { $0.isSame(as: b) && !$0.cancelled }) ?? bookings.firstIndex(where: { $0.isSame(as: b) })
        // A stay that was cancelled and is booked again comes under a new code: that is a booking of its own, not a
        // note on the cancelled entry (which may only be kept because of its door code).
        if let i = match, bookings[i].cancelled, code.count >= 4,
           bookings[i].bookingReference.trimmingCharacters(in: .whitespaces).uppercased() != code {
            match = nil
        }
        // moved to other dates by a later mail: the old dates must not stay behind as a stay of their own
        if match == nil, let moved { match = movedEntry(for: b, at: moved) }
        let stay: TravelBooking
        var otherCode: String?
        var heardAt: Date?
        let oldOffer = match.flatMap { bookings[$0].accessSealed }
        if let i = match {
            // Only a mail that names the stay's own booking code may change what is stored (new dates, another
            // address). Any other mail about "the same" stay – same name and day is all it takes, and anyone can
            // write that – only fills in what is still empty; it never replaces the code, the address or the dates.
            let stored = bookings[i].bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
            let trusted = code.count >= 4 && stored == code
            var updated = trusted ? b : bookings[i]
            updated.id = bookings[i].id
            if trusted {
                updated.fill(from: bookings[i])      // keep what this mail does not mention (city, link entered by hand)
                updated.camp = bookings[i].camp; updated.lat = bookings[i].lat; updated.lon = bookings[i].lon
                updated.country = bookings[i].country; updated.note = bookings[i].note
                updated.driveKm = bookings[i].driveKm; updated.driveMinutes = bookings[i].driveMinutes
                // a mail without a check-out day (a reminder, the host's note for the arrival) comes as "0 nights":
                // it does not shorten the stay
                if b.kind == .hotel, b.nights == 0, bookings[i].nights > 0,
                   TravelBooking.dayIndex(b.start) >= TravelBooking.dayIndex(bookings[i].start),
                   TravelBooking.dayIndex(b.start) <= TravelBooking.dayIndex(bookings[i].end) {
                    updated.start = bookings[i].start
                    updated.end = bookings[i].end
                }
            } else {
                updated.fill(from: b)
                // Another code for the very same nights (isSame lets nothing else through): the hotel's own number
                // next to the portal's – or the stay booked anew. Nothing is replaced, the code is noted.
                if code.count >= 4, !stored.isEmpty, code != stored { otherCode = code }
            }
            // A mail never enters or replaces the way in: what is stored was typed or accepted by the owner, and a
            // mail can come from anyone. What it says waits as a proposal (see `offer`).
            updated.access = bookings[i].access
            updated.accessSealed = bookings[i].accessSealed
            offer(b.access, to: &updated, isNew: false)
            updated.modified = bookings[i].modified
            // (a change notice naming the dates the stay stands on changes nothing – that it spoke is kept all the same)
            if trusted { heardAt = moved }
            if updated == bookings[i] {
                if let heardAt { noteHeard(heardAt, for: updated.id) }
                if let otherCode { noteOtherCode(otherCode, for: updated.id) }
                return false
            }
            updated.modified = Date()
            bookings[i] = updated
            stay = updated
        } else {
            var new = b
            new.modified = Date()
            new.access = nil
            new.accessSealed = nil
            offer(b.access, to: &new, isNew: true)
            bookings.append(new)
            stay = new
        }
        guard save(bookings.sorted { $0.start < $1.start }) else { return false }
        if let heardAt { noteHeard(heardAt, for: stay.id) }
        if let otherCode { noteOtherCode(otherCode, for: stay.id) }
        announceOffer(stay, replacing: oldOffer)
        DeviceSync.scheduleSync()
        return true
    }

    /// Saves a booking that was entered or edited by hand (matched by its id, not by name or code).
    @discardableResult
    func store(_ booking: TravelBooking) -> Bool {
        var b = booking
        b.modified = Date()
        var next = bookings
        let previous = next.first(where: { $0.id == b.id })
        // An accepted proposal must still be available after a restart if the keychain is
        // unavailable. Only remove its encrypted copy once the new code is confirmed.
        let needsConfirmation = previous?.accessSealed != nil && b.accessSealed == nil
            && (previous?.access != b.access || unsavedCodes.contains(b.id) || deletePending.contains(b.id.uuidString))
        if needsConfirmation { b.accessSealed = previous?.accessSealed }
        if let i = next.firstIndex(where: { $0.id == b.id }) { next[i] = b } else { next.append(b) }
        guard save(next.sorted { $0.start < $1.start }) else { return false }
        if needsConfirmation {
            guard !unsavedCodes.contains(b.id), !deletePending.contains(b.id.uuidString) else { return false }
            next = bookings
            if let i = next.firstIndex(where: { $0.id == b.id }) { next[i].accessSealed = nil }
            guard save(next) else { return false }
        }
        DeviceSync.scheduleSync()
        return true
    }

    @discardableResult
    func delete(_ ids: [UUID]) -> Bool {
        guard save(bookings.filter { !ids.contains($0.id) }) else { return false }
        DeviceSync.noteDeleted(ids)
        return true
    }

    func deleteAll() { delete(bookings.map(\.id)) }

    /// Result of a sync with the other devices.
    @discardableResult
    func replaceAll(_ merged: [TravelBooking]) -> Bool {
        let sorted = merged.sorted { $0.start < $1.start }
        guard sorted != bookings else { return true }
        return save(sorted) && mergeDuplicates()
    }

    /// The bookings of a trip: those whose days touch the trip's days (both are calendar days, counted alike).
    func bookings(for trip: Trip) -> [TravelBooking] {
        let first = trip.firstDay, last = trip.lastDay
        return bookings.filter { TravelBooking.dayIndex($0.start) <= last && TravelBooking.dayIndex($0.end) >= first }
    }
}
