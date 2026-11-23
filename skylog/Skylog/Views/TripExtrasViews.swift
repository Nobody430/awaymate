import SwiftUI

/// What does not add up in a trip: nights without a stay, overlapping stays, another airport, passport.
struct TripHintsSection: View {
    let issues: [TripCheck.Issue]

    var body: some View {
        if !issues.isEmpty {
            Section("Hinweise") {
                ForEach(issues) { issue in
                    Label {
                        Text(issue.text).font(.subheadline)
                    } icon: {
                        Image(systemName: issue.icon).foregroundStyle(issue.serious ? Color.red : Color.orange)
                    }
                }
            }
        }
    }
}

/// Name and address of a stay in large letters, to hold up to a driver. Works without a connection.
struct AddressCardView: View {
    let booking: TravelBooking
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private var address: String {
        [booking.address, booking.address.localizedCaseInsensitiveContains(booking.city) ? "" : booking.city]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                Text(booking.name)
                    .font(.system(size: 44, weight: .bold))
                    .minimumScaleFactor(0.4)
                Text(address.isEmpty ? String(localized: "Keine Adresse eingetragen.") : address)
                    .font(.system(size: 34, weight: .medium))
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(address.isEmpty ? .secondary : .primary)
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = ([booking.name] + (address.isEmpty ? [] : [address])).joined(separator: "\n")
                    copied = true
                } label: {
                    Label(copied ? String(localized: "Kopiert") : String(localized: "Adresse kopieren"),
                          systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

/// Emergency number, plugs, currency, time difference and tipping for the countries of a trip.
struct CountryInfoView: View {
    struct Country: Identifiable {
        let code: String
        let tz: TimeZone
        var id: String { code }
    }

    let countries: [Country]
    let homeTZ: TimeZone
    @State private var rates: [String: Double] = FXCache.rates

    /// The countries the flights of a trip land in, without the one the trip starts from.
    static func countries(of flights: [Flight]) -> [Country] {
        let home = flights.first?.departure.countryCode
        var seen: Set<String> = []
        return flights.compactMap { f in
            guard let c = f.arrival.countryCode?.uppercased(), c != home?.uppercased(), CountryInfo.info(c) != nil,
                  seen.insert(c).inserted else { return nil }
            return Country(code: c, tz: f.arrival.tz)
        }
    }

    var body: some View {
        List {
            ForEach(countries) { c in
                Section(CountryInfo.name(c.code)) {
                    if let n = CountryInfo.emergencyText(c.code) { row("Notruf", n, "cross.case") }
                    if let info = CountryInfo.info(c.code) {
                        row("Steckdose", String(localized: "Typ \(info.plugs) · \(info.voltage) V"), "powerplug")
                        if info.currency != "CHF" {
                            row("Währung", rates[info.currency].map {
                                "1 CHF = \($0.formatted(.number.precision(.significantDigits(3...5)))) \(info.currency)"
                            } ?? info.currency, "banknote")
                        }
                    }
                    row("Zeitverschiebung", offset(c.tz), "globe")
                    if let tip = CountryInfo.tip(c.code) { row("Trinkgeld", tip.label, "hand.thumbsup") }
                }
            }
            Section {} footer: {
                Text("Richtwerte ohne Gewähr. Der Wechselkurs wird bei Verbindung aktualisiert, alles andere ist auch offline da.")
            }
        }
        .navigationTitle("Landesinfo")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for currency in Set(countries.compactMap { CountryInfo.info($0.code)?.currency }) where currency != "CHF" {
                if let r = try? await FX.perCHF(currency) { rates[currency] = r }
            }
            FXCache.rates = rates
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String, _ icon: String) -> some View {
        LabeledContent {
            Text(value).multilineTextAlignment(.trailing)
        } label: {
            Label(title, systemImage: icon)
        }
    }

    private func offset(_ tz: TimeZone) -> String {
        let diff = (tz.secondsFromGMT() - homeTZ.secondsFromGMT()) / 60
        if diff == 0 { return String(localized: "keine") }
        let h = Double(abs(diff)) / 60
        return (diff > 0 ? "+" : "−") + h.formatted(.number.precision(.fractionLength(0...1))) + " h"
    }
}

/// Last known exchange rates, so the country page also shows them without a connection.
enum FXCache {
    static var rates: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "fxRates") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "fxRates") }
    }
}

/// How to get into the stay, in large letters: door code, key box, the host's note.
struct AccessCardView: View {
    let bookings: [TravelBooking]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(bookings) { b in
                        VStack(alignment: .leading, spacing: 10) {
                            Label(b.name, systemImage: "key.fill").font(.headline).foregroundStyle(.secondary)
                            Text(b.access ?? "")
                                .font(.system(size: 40, weight: .bold))
                                .minimumScaleFactor(0.5)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Zugang")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("deviceDidShake")
}

extension UIWindow {
    /// SwiftUI has no shake gesture of its own: the window passes it on.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { NotificationCenter.default.post(name: .deviceDidShake, object: nil) }
        super.motionEnded(motion, with: event)
    }
}
