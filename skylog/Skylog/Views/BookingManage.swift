import SwiftUI
import MapKit

/// Where a booking can be managed: the provider's "my bookings" page, a link entered by hand, or a web search.
enum ManageLinks {
    private static let providers: [(match: String, url: String)] = [
        ("booking.com", "https://secure.booking.com/myreservations.html"),
        ("airbnb", "https://www.airbnb.com/trips"),
        ("expedia", "https://www.expedia.com/trips"),
        ("hotels.com", "https://www.hotels.com/trips"),
        ("agoda", "https://www.agoda.com/account/bookings.html"),
    ]

    private static func search(_ text: String) -> URL? {
        var c = URLComponents(string: "https://www.google.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: text)]
        return c.url
    }

    /// Link for a hotel or other booking and whether it leads straight to the provider (false = web search).
    static func booking(_ b: TravelBooking) -> (url: URL, direct: Bool)? {
        if let own = b.manageURL?.trimmingCharacters(in: .whitespaces), !own.isEmpty,
           let url = URL(string: own.contains("://") ? own : "https://" + own), Safe.web(url) {
            return (url, true)
        }
        let provider = b.provider.lowercased()
        if let hit = providers.first(where: { provider.contains($0.match) }), let url = URL(string: hit.url) { return (url, true) }
        guard let url = search([b.name, b.city].filter { !$0.isEmpty }.joined(separator: " ")) else { return nil }
        return (url, false)
    }

    /// Airlines have no common link format: search for the airline's "manage booking" page.
    static func flight(_ f: Flight) -> URL? {
        search((f.airlineName ?? String(f.number.prefix(2))) + " " + String(localized: "Buchung verwalten"))
    }
}

/// Booking code of a flight with a way to the airline's booking page.
struct FlightBookingCard: View {
    let flight: Flight
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            if !flight.isPast, let url = ManageLinks.flight(flight) {
                Button {
                    if let code = flight.bookingReference, !code.isEmpty {
                        Safe.copyPrivate(code)
                        copied = true
                    }
                    openURL(url)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "ticket").font(.title3).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Buchung verwalten").font(.headline)
                            if let code = flight.bookingReference, !code.isEmpty {
                                Text(copied ? String(localized: "Code \(code) kopiert") : String(localized: "Code \(code)"))
                                    .font(.caption).foregroundStyle(.secondary)
                            } else {
                                Text("Check-in, Sitzplatz, Umbuchung bei der Airline").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Add a booking by hand or correct one that was imported.
struct BookingEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var booking: TravelBooking
    @State private var showingAddress = false
    @State private var showingAccess = false
    /// Proposals (from an assistant or a mail) the owner decided about in this sheet; they count once the stay is saved
    @State private var decided: [String] = []
    /// What a mail proposed and the owner decided about here: not offered again when the mail is read once more
    @State private var decidedMail: [String] = []
    @State private var notFound = false
    @State private var noAddress = false
    /// A stay that already had a code when the sheet opened keeps it covered until Face ID; one typed in here stays visible
    @State private var codeCovered = false
    /// Leaving the app (app switcher, control centre) hides what is typed into the access field before iOS takes its picture
    @Environment(\.scenePhase) private var scenePhase
    private var lock = CodeLock.shared

    private func go(_ action: @escaping @MainActor (MKMapItem) -> Void) {
        Task { notFound = !(await Ride.to(booking, action)) }
    }
    private let isNew: Bool
    /// The stay as this sheet first showed it (nil for a new one). Saving writes only what differs from it.
    private let original: TravelBooking?

    /// A stay always has the access section. Any other booking gets it once it carries a note or a proposal – now
    /// or when the sheet opened, so the section does not vanish while a proposal is being decided.
    private var showsAccess: Bool {
        if booking.kind == .hotel || booking.accessSealed != nil || original?.accessSealed != nil { return true }
        let now = booking.access ?? "", before = original?.access ?? ""
        return !now.isEmpty || !before.isEmpty
    }

    /// `camp: true` starts a new night in the camper (kind of place and note instead of booking details).
    init(booking: TravelBooking? = nil, start: Date = Date(), end: Date? = nil, camp: Bool = false) {
        isNew = booking == nil
        let begin = Calendar.current.startOfDay(for: start)
        // show and edit the stay's calendar days in the current time zone
        var existing = booking
        if let b = booking { existing?.start = b.startDay; existing?.end = b.endDay }
        var fresh = TravelBooking(kind: .hotel, name: "", city: "", start: begin,
                                  end: end ?? Calendar.current.date(byAdding: .day, value: 1, to: begin) ?? begin)
        if camp { fresh.camp = CampKind.site.rawValue }
        original = existing
        _booking = State(initialValue: existing ?? fresh)
        _codeCovered = State(initialValue: !(existing?.access ?? "").isEmpty || existing?.accessSealed != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !isNew, let link = ManageLinks.booking(booking) {
                    Section {
                        Button {
                            if !booking.bookingReference.isEmpty { Safe.copyPrivate(booking.bookingReference) }
                            openURL(link.url)
                        } label: {
                            Label(link.direct ? String(localized: "Buchung verwalten") : String(localized: "Im Web suchen"),
                                  systemImage: link.direct ? "arrow.up.right.square" : "magnifyingglass")
                        }
                    } footer: {
                        if !booking.bookingReference.isEmpty { Text("Der Buchungscode wird dabei kopiert.") }
                    }
                }
                if !isNew, booking.kind == .hotel {
                    Section {
                        Button { if !booking.hasPlace { noAddress = true } else { Task { await Ride.uber(to: booking) } } } label: {
                            Label("Uber von meinem Standort", systemImage: "car.side.fill")
                        }
                        if noAddress, !booking.hasPlace {
                            Text("Für Uber fehlt die genaue Adresse dieser Unterkunft. Trag sie oben ein, damit du am richtigen Ort ankommst.")
                                .font(.caption).foregroundStyle(.orange)
                        }
                        Button { go(Ride.route) } label: { Label("Route von meinem Standort", systemImage: "location") }
                        Button { showingAddress = true } label: {
                            Label("Adresse gross anzeigen", systemImage: "textformat.size")
                        }
                        if notFound { Text("Die Unterkunft wurde auf der Karte nicht gefunden. Trag eine Adresse ein.").font(.caption).foregroundStyle(.orange) }
                    } header: {
                        Text("Hinkommen")
                    } footer: {
                        Text("Uber und Route starten dort, wo du gerade bist. Die grosse Adresse ist zum Zeigen im Taxi und funktioniert auch ohne Internet.")
                    }
                }
                Section {
                    Picker("Art", selection: $booking.kind) {
                        ForEach(TravelBooking.Kind.allCases, id: \.self) { Label($0.label, systemImage: $0.icon).tag($0) }
                    }
                    TextField("Name", text: $booking.name)
                    TextField("Ort", text: $booking.city)
                    TextField("Adresse", text: $booking.address, axis: .vertical)
                    if booking.camp != nil {
                        Picker("Art des Platzes", selection: Binding(get: { booking.camp ?? CampKind.site.rawValue }, set: { booking.camp = $0 })) {
                            ForEach(CampKind.allCases) { Text($0.label).tag($0.rawValue) }
                        }
                        TextField("Notiz", text: Binding(get: { booking.note ?? "" }, set: { booking.note = $0.isEmpty ? nil : $0 }), axis: .vertical)
                    }
                }
                // also for a rental car or a ferry once it carries a note or an assistant's proposal: the card on the trip
                // page says "tap and check", and this is the only place where that can be done
                if showsAccess {
                    Section {
                        if codeCovered && !lock.isOpen {
                            Button { Task { await lock.unlock() } } label: { Label("Code anzeigen", systemImage: CodeLock.symbol) }
                            if let p = lock.problem { Text(p).font(.footnote).foregroundStyle(.secondary) }
                        } else {
                        if let sealed = booking.accessSealed, let note = AccessSeal.read(sealed) {
                            // An assistant stored this through the connector, or a mail named it: it only counts
                            // after a yes here. Nothing from outside enters a way in by itself.
                            let proposal = note.text
                            let fromMail = note.origin == .mail
                            VStack(alignment: .leading, spacing: 8) {
                                Label(fromMail ? String(localized: "Aus einer Mail") : String(localized: "Von einem Assistenten hinterlegt"),
                                      systemImage: fromMail ? "envelope" : "sparkles").font(.subheadline.weight(.semibold))
                                if proposal.isEmpty {
                                    Text("Er möchte den bisherigen Zugangshinweis entfernen.").font(.subheadline)
                                } else {
                                    Text(proposal).font(.body.monospaced()).opacity(scenePhase == .active ? 1 : 0)
                                }
                                if !(booking.access ?? "").isEmpty, !proposal.isEmpty {
                                    Text("Bisher: \(booking.access ?? "")").font(.caption).foregroundStyle(.secondary).opacity(scenePhase == .active ? 1 : 0)
                                }
                                if fromMail {
                                    Text("Möchtest du das eintragen? Eine Mail kann von jedem kommen – trag es nur ein, wenn sie wirklich von deiner Unterkunft ist.")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                HStack {
                                    Button(fromMail ? String(localized: "Hinweis eintragen") : String(localized: "Übernehmen")) {
                                        booking.access = proposal.isEmpty ? nil : proposal
                                        booking.accessSealed = nil
                                        decided.append(sealed)
                                        if fromMail { decidedMail.append(proposal) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    Button("Verwerfen", role: .destructive) {
                                        booking.accessSealed = nil
                                        decided.append(sealed)
                                        if fromMail { decidedMail.append(proposal) }
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        } else if let sealed = booking.accessSealed {
                            // locked with a key this device does not hold (set up anew, keychain not carried over)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Für diese Buchung wartet ein Zugangshinweis, den dieses Gerät nicht öffnen kann. Öffne die Buchung auf einem anderen deiner Geräte – oder verwirf ihn und trag den Hinweis von Hand ein.")
                                    .font(.subheadline)
                                Button("Verwerfen", role: .destructive) {
                                    booking.accessSealed = nil
                                    decided.append(sealed)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        TextField("Türcode, Schlüsselbox, Hinweis", text: Binding(get: { booking.access ?? "" },
                                                                               set: { booking.access = $0.isEmpty ? nil : $0 }), axis: .vertical)
                            .autocorrectionDisabled()
                            .opacity(scenePhase == .active ? 1 : 0)
                        if !isNew, !(booking.access ?? "").isEmpty {
                            Button { showingAccess = true } label: { Label("Zugang gross anzeigen", systemImage: "key") }
                        }
                        }
                        if BookingStore.shared.unsavedCodes.contains(booking.id) {
                            Label("Noch nicht sicher gespeichert – der Schlüsselbund nimmt den Code gerade nicht an. Lass die App offen, sie versucht es wieder.", systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    } header: {
                        Text("Zugang")
                    } footer: {
                        Text("Nur für dich, wie du hineinkommst. Während des Aufenthalts genügt es, das iPhone zu schütteln: Dann erscheint der Zugang gross auf dem Bildschirm.")
                    }
                }
                Section {
                    DatePicker("Von", selection: $booking.start, displayedComponents: .date)
                    DatePicker("Bis", selection: $booking.end, in: booking.start..., displayedComponents: .date)
                }
                Section {
                    TextField("Buchungscode", text: $booking.bookingReference)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    TextField("Gebucht über (z.B. Booking.com)", text: $booking.provider)
                    TextField("Link zur Buchung", text: Binding(get: { booking.manageURL ?? "" },
                                                              set: { booking.manageURL = $0.isEmpty ? nil : $0 }))
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("Den Link findest du in der Bestätigungsmail („Buchung verwalten“). Ohne Link öffnet die App die Buchungsseite des Anbieters.")
                }
                if !isNew {
                    Section {
                        Button("Buchung löschen", role: .destructive) {
                            if BookingStore.shared.delete([booking.id]) { dismiss() }
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddress) { AddressCardView(booking: booking) }
            .sheet(isPresented: $showingAccess) { AccessCardView(bookings: [booking]) }
            .navigationTitle(isNew ? String(localized: "Buchung hinzufügen") : booking.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if booking.end < booking.start { booking.end = booking.start }
                        // the days as picked here, in the form that reads the same in every time zone (on a copy:
                        // the date fields on screen must not jump while the sheet closes)
                        var kept = booking
                        kept.start = TravelBooking.stored(day: booking.start)
                        kept.end = TravelBooking.stored(day: booking.end)
                        // Only what was changed in this sheet is written. The stay as it is stored now can be newer
                        // than the copy the sheet started from (a mail filled in the door code, another device
                        // corrected the address): writing the whole copy back undid that, and a door code that had
                        // arrived in the meantime was deleted on every device.
                        if let original {
                            // removed in the meantime (on another device, by an assistant): it stays removed – writing
                            // the sheet's copy back would bring the whole old entry up again
                            guard let now = BookingStore.shared.bookings.first(where: { $0.id == booking.id }) else {
                                dismiss()
                                return
                            }
                            var merged = now
                            if booking.kind != original.kind { merged.kind = booking.kind }
                            if booking.name != original.name { merged.name = booking.name }
                            if booking.city != original.city { merged.city = booking.city }
                            if booking.address != original.address { merged.address = booking.address }
                            if booking.start != original.start { merged.start = kept.start }
                            if booking.end != original.end { merged.end = kept.end }
                            if booking.bookingReference != original.bookingReference { merged.bookingReference = booking.bookingReference }
                            if booking.provider != original.provider { merged.provider = booking.provider }
                            if booking.manageURL != original.manageURL { merged.manageURL = booking.manageURL }
                            if booking.access != original.access { merged.access = booking.access }
                            if booking.accessSealed != original.accessSealed, now.accessSealed == original.accessSealed {
                                merged.accessSealed = booking.accessSealed
                            }
                            if booking.camp != original.camp { merged.camp = booking.camp }
                            if booking.note != original.note { merged.note = booking.note }
                            kept = merged
                        }
                        if kept.end < kept.start { kept.end = kept.start }
                        guard BookingStore.shared.store(kept) else { return }
                        // an assistant's proposal only counts as dealt with once what was decided is really kept;
                        // otherwise it shows up again instead of getting lost
                        let text = kept.access ?? ""
                        let (inVault, sure) = AccessVault.read(booking.id)
                        if sure && (text.isEmpty ? inVault == nil : inVault == text) {
                            decided.forEach(AccessSeal.handled)
                            decidedMail.forEach { AccessSeal.decided(mailText: $0, for: booking.id) }
                        }
                        dismiss()
                    }
                    .disabled(booking.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Links to the live radio of air traffic control at the two airports (LiveATC, in the browser).
struct ATCRadioCard: View {
    let flight: Flight
    @Environment(\.openURL) private var openURL

    private func link(_ e: FlightEndpoint) -> URL? {
        guard let icao = e.icao, icao.count == 4 else { return nil }
        return URL(string: "https://www.liveatc.net/search/?icao=" + icao.uppercased())
    }

    var body: some View {
        VStack(spacing: 0) {
            if !flight.isPast, link(flight.departure) != nil || link(flight.arrival) != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Flugfunk mithören", systemImage: "antenna.radiowaves.left.and.right").font(.headline)
                    HStack {
                        if let url = link(flight.departure) {
                            Button { openURL(url) } label: { Text("Abflug \(flight.departure.code)").frame(maxWidth: .infinity) }
                        }
                        if let url = link(flight.arrival) {
                            Button { openURL(url) } label: { Text("Ankunft \(flight.arrival.code)").frame(maxWidth: .infinity) }
                        }
                    }
                    .buttonStyle(.bordered)
                    Text("Öffnet LiveATC im Browser: der Funk zwischen Flugsicherung und Piloten am Flughafen. Nicht jeder Flughafen hat einen Stream, und in manchen Ländern ist das Mithören nicht erlaubt.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}
