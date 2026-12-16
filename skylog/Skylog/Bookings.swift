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

    /// The words of the name that tell one place from another: no short words, no "hotel", not the city itself.
    private var nameWords: Set<String> {
        let common: Set<String> = ["hotel", "hostel", "apartment", "apartments", "apartamento", "apartamentos", "appartement",
                                   "wohnung", "suites", "suite", "resort", "residence", "studio", "house", "rooms", "center", "centre", "centro"]
        let cityWords = Set(city.lowercased().split { !$0.isLetter }.map(String.init))
        return Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .filter { $0.count >= 5 && !common.contains($0) && !cityWords.contains($0) })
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
    private let file = URL.documentsDirectory.appending(path: "bookings.json")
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

    init() { load() }

    private func load() {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let loaded = SafeFile.load([TravelBooking].self, from: file, decoder: d)
        writable = loaded.writable
        locked = loaded.locked
        bookings = loaded.value ?? []
        // a file written by an older build still holds door codes: move them over and write the file without them
        legacyCodesInFile = loaded.value?.contains(where: { !($0.access ?? "").isEmpty }) == true
        // The codes first: the file never holds them, and folding duplicates saves – a save must see the codes that
        // exist, or it would take "not in memory" for "removed".
        takeAccessFromVault()
        mergeDuplicates()
        if legacyCodesInFile { save() } else { keepAccessInVault() }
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
        var known = AccessVault.known, pendingDelete = deletePending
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
        if unsaved != unsavedCodes { unsavedCodes = unsaved }
    }

    /// Before a sync and when the app comes to the front: look what the keychain brought from other devices.
    func refreshAccess() {
        // a code the keychain did not take yet (or a removal it refused) is tried again each time the app comes to the front
        let waiting = !unsavedCodes.isEmpty || !deletePending.isEmpty
        if takeAccessFromVault() || waiting { save() }
    }

    /// Folds entries of the same booking into one (older versions imported a stay twice when two mails
    /// described it differently, or when the phone had changed time zone in between).
    private func mergeDuplicates() {
        var kept: [TravelBooking] = []
        var removed: [UUID] = []
        // the entry with a booking code first, then the most recently changed
        let ordered = bookings.sorted {
            if $0.bookingReference.isEmpty != $1.bookingReference.isEmpty { return !$0.bookingReference.isEmpty }
            return ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast)
        }
        for b in ordered {
            if let i = kept.firstIndex(where: { $0.isSame(as: b) && $0.cancelled == b.cancelled }) {
                let before = kept[i]
                kept[i].fill(from: b)
                if kept[i] != before { kept[i].modified = Date() }
                // the code of the entry that goes moves to the one that stays
                if (kept[i].access ?? "") != (before.access ?? "") { changedCodes.insert(kept[i].id) }
                removed.append(b.id)
            } else {
                kept.append(b)
            }
        }
        guard !removed.isEmpty else { return }
        removedIDs.formUnion(removed)
        bookings = kept.sorted { $0.start < $1.start }
        save()
        DeviceSync.noteDeleted(removed)
        DeviceSync.scheduleSync()
    }

    @ObservationIgnored private var writable = true
    /// The bookings file on disk still holds door codes from an older build (see save)
    @ObservationIgnored private var legacyCodesInFile = false

    /// Stays the traveller is in today – the one checked into today first.
    var staysNow: [TravelBooking] {
        let now = Date()
        let today = Int(floor((now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: now))) / 86400))
        return bookings.filter {
            $0.kind == .hotel && !$0.cancelled && TravelBooking.dayIndex($0.start) <= today && today <= TravelBooking.dayIndex($0.end)
        }.sorted { $0.start > $1.start }
    }

    private func save() {
        guard writable else { return }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        // Door codes go into the keychain first; the file on the phone then holds every booking without its code
        // (the file is part of phone backups, the keychain entry is protected separately). A code stays in the file
        // only in the rare case that the keychain did not take it, so it can never get lost.
        // Only codes changed on this device are written or removed there (see changedCodes); what another of the
        // owner's devices stored meanwhile is read when the app comes to the front and before each sync – not here,
        // that would be one keychain query per booking on every save.
        keepAccessInVault()
        // The file never takes a door code. The one exception: a file an older build wrote still holds codes, and they
        // stay in it until the keychain has confirmed them – otherwise an update could lose them.
        var allKept = true
        let plain = bookings.map { booking -> TravelBooking in
            guard let text = booking.access, !text.isEmpty else { return booking }
            let kept = AccessVault.get(booking.id) == text
            if !kept { allKept = false }
            // never into the file – except a code an older build wrote there, until the keychain has confirmed it
            if !kept && legacyCodesInFile { return booking }
            var b = booking
            b.access = nil
            return b
        }
        if allKept { legacyCodesInFile = false }
        // the file is kept locked while the phone is locked; it only holds a door code when the keychain refused one
        try? e.encode(plain).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        if !allKept { DiagLog.add("schluesselbund", "Ein Zugangshinweis wartet auf den Schlüsselbund – wird wiederholt (nur im Speicher, nicht in der Datei)") }
        HotelRoute.replan()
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
            DiagLog.add("mail", "Zugangshinweis aus einer Mail nicht vorgemerkt: der Schlüsselbund ist gerade nicht verfügbar")
            return
        }
        // The older word of a mail that this one replaces is done with: should a newer copy of the stay still
        // carry it (the server's, changed meanwhile elsewhere), it does not come back in place of this one.
        if let old = stay.accessSealed { AccessSeal.handled(old) }
        stay.accessSealed = sealed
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
        let code = b.bookingReference.trimmingCharacters(in: .whitespaces).uppercased()
        if b.cancelled {
            let before = bookings.count
            // Only a cancellation that names the booking's own code removes it: anyone can write "your stay at
            // hotel X is cancelled", but not with the right code.
            let hit: (TravelBooking) -> Bool = { $0.isSame(as: b) && code.count >= 4 && $0.bookingReference.trimmingCharacters(in: .whitespaces).uppercased() == code }
            // A stay that carries a door code is never deleted by a mail: it is marked as cancelled and keeps its
            // code, so a forged cancellation can at worst grey out a stay, never lose the way in.
            let keep: (TravelBooking) -> Bool = { hit($0) && !($0.access ?? "").isEmpty }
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
            if rebooked {
                Self.otherCodes = others
                DiagLog.add("mail", "Storno für den alten Buchungscode: Aufenthalt läuft unter dem neuen Code weiter")
            }
            var marked = false
            for i in bookings.indices where keep(bookings[i]) && !bookings[i].cancelled {
                bookings[i].cancelled = true
                bookings[i].modified = Date()
                marked = true
            }
            let gone = bookings.filter { hit($0) && !keep($0) }
            DeviceSync.noteDeleted(gone.map(\.id))
            removedIDs.formUnion(gone.map(\.id))
            bookings.removeAll { hit($0) && !keep($0) }
            save()
            if marked || rebooked { DeviceSync.scheduleSync() }
            return bookings.count != before || marked || rebooked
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
                if code.count >= 4, !stored.isEmpty { noteOtherCode(code, for: bookings[i].id) }
            }
            // A mail never enters or replaces the way in: what is stored was typed or accepted by the owner, and a
            // mail can come from anyone. What it says waits as a proposal (see `offer`).
            updated.access = bookings[i].access
            updated.accessSealed = bookings[i].accessSealed
            offer(b.access, to: &updated, isNew: false)
            updated.modified = bookings[i].modified
            // (a change notice naming the dates the stay stands on changes nothing – that it spoke is kept all the same)
            if trusted, let moved { noteHeard(moved, for: bookings[i].id) }
            if updated == bookings[i] { return false }     // nothing new – no second notification
            updated.modified = Date()
            if (updated.access ?? "") != (bookings[i].access ?? "") { changedCodes.insert(updated.id) }
            bookings[i] = updated
        } else {
            var new = b
            new.modified = Date()
            new.access = nil
            new.accessSealed = nil
            offer(b.access, to: &new, isNew: true)
            bookings.append(new)
        }
        bookings.sort { $0.start < $1.start }
        save()
        DeviceSync.scheduleSync()
        return true
    }

    /// Saves a booking that was entered or edited by hand (matched by its id, not by name or code).
    func store(_ booking: TravelBooking) {
        var b = booking
        b.modified = Date()
        if (bookings.first(where: { $0.id == b.id })?.access ?? "") != (b.access ?? "") { changedCodes.insert(b.id) }
        if let i = bookings.firstIndex(where: { $0.id == b.id }) { bookings[i] = b } else { bookings.append(b) }
        bookings.sort { $0.start < $1.start }
        save()
        DeviceSync.scheduleSync()
    }

    func delete(_ ids: [UUID]) {
        removedIDs.formUnion(ids)
        bookings.removeAll { ids.contains($0.id) }
        save()
        DeviceSync.noteDeleted(ids)
    }

    func deleteAll() {
        DeviceSync.noteDeleted(bookings.map(\.id))
        removedIDs.formUnion(bookings.map(\.id))
        bookings = []
        save()
    }

    /// Result of a sync with the other devices.
    func replaceAll(_ merged: [TravelBooking]) {
        let sorted = merged.sorted { $0.start < $1.start }
        guard sorted != bookings else { return }
        removedIDs.formUnion(Set(bookings.map(\.id)).subtracting(sorted.map(\.id)))
        let before = Dictionary(bookings.map { ($0.id, $0.access ?? "") }, uniquingKeysWith: { a, _ in a })
        for b in sorted where (b.access ?? "") != (before[b.id] ?? "") { changedCodes.insert(b.id) }
        bookings = sorted
        save()
        mergeDuplicates()       // another device may still hold both copies
    }

    /// The bookings of a trip: those whose days touch the trip's days (both are calendar days, counted alike).
    func bookings(for trip: Trip) -> [TravelBooking] {
        let first = trip.firstDay, last = trip.lastDay
        return bookings.filter { TravelBooking.dayIndex($0.start) <= last && TravelBooking.dayIndex($0.end) >= first }
    }
}
