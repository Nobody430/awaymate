import SwiftUI

/// Enter a flight completely by hand (no API calls). Airports come from the bundled database.
struct ManualFlightView: View {
    @Environment(FlightStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onSaved: (() -> Void)? = nil

    @State private var number = ""
    @State private var date = Date()
    @State private var from = ""
    @State private var to = ""
    @State private var withTimes = true
    @State private var departure = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var arrival = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var arrivalNextDay = false
    @State private var airline = ""
    @State private var seat = ""
    @State private var reference = ""

    private var fromInfo: AirportLookup.Info? { from.count == 3 ? AirportLookup.bundledInfo(from) : nil }
    private var toInfo: AirportLookup.Info? { to.count == 3 ? AirportLookup.bundledInfo(to) : nil }
    private var valid: Bool { FlightStore.normalizedNumber(number).count >= 3 && fromInfo != nil && toInfo != nil && from != to }

    var body: some View {
        Form {
            Section {
                TextField("Flugnummer, z.B. LX1612", text: $number)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                DatePicker("Datum", selection: $date, displayedComponents: .date)
                TextField("Airline (optional)", text: $airline)
            }
            Section("Von") {
                AirportPickerField(title: String(localized: "Stadt oder Flughafen, z.B. Zürich"), code: $from)
            }
            Section {
                AirportPickerField(title: String(localized: "Stadt oder Flughafen, z.B. Bangkok"), code: $to)
            } header: {
                Text("Nach")
            } footer: {
                Text("Tippe den Namen der Stadt und wähle den Flughafen aus der Liste.")
            }
            Section {
                Toggle("Uhrzeiten eintragen", isOn: $withTimes)
                if withTimes {
                    DatePicker("Abflug (Ortszeit)", selection: $departure, displayedComponents: .hourAndMinute)
                    DatePicker("Ankunft (Ortszeit)", selection: $arrival, displayedComponents: .hourAndMinute)
                    Toggle("Ankunft am nächsten Tag", isOn: $arrivalNextDay)
                    Text("Bei einem Nachtflug erkennt die App den nächsten Tag auch von selbst.").font(.caption).foregroundStyle(.secondary)
                }
                TextField("Sitzplatz (optional)", text: $seat).textInputAutocapitalization(.characters)
                TextField("Buchungscode", text: $reference).textInputAutocapitalization(.characters).autocorrectionDisabled()
            }
        }
        .navigationTitle("Flug manuell eintragen")
        .onAppear {
            if from.isEmpty, let home = UserDefaults.standard.string(forKey: "homeAirport"), home.count == 3 { from = home }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern") { save() }.disabled(!valid)
            }
        }
    }

    private func airportField(_ title: String, text: Binding<String>, info: AirportLookup.Info?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField(title, text: Binding(get: { text.wrappedValue },
                                           set: { text.wrappedValue = String($0.uppercased().filter(\.isLetter).prefix(3)) }))
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                .font(.headline.monospaced())
            if let info {
                Text("\(info.name ?? "") · \(info.city ?? "") \(info.countryCode ?? "")").font(.caption).foregroundStyle(.secondary)
            } else if text.wrappedValue.count == 3 {
                Text("Unbekannter Flughafen-Code").font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func endpoint(_ code: String, _ info: AirportLookup.Info?, time: Date?, dayOffset: Int) -> FlightEndpoint {
        var e = FlightEndpoint(iata: code, name: info?.name, city: info?.city, countryCode: info?.countryCode,
                               lat: info?.lat, lon: info?.lon, timeZone: info?.timeZone)
        if let time {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = e.tz
            // read as Gregorian day, month and year: on a phone with another calendar (Buddhist, Japanese, Islamic)
            // the phone's own calendar gives other numbers, and the flight landed centuries off
            var here = Calendar(identifier: .gregorian)
            here.timeZone = .current
            let d = here.dateComponents([.year, .month, .day], from: date)
            let t = here.dateComponents([.hour, .minute], from: time)
            if let base = cal.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: t.hour, minute: t.minute)) {
                e.scheduled = cal.date(byAdding: .day, value: dayOffset, to: base)
            }
        }
        return e
    }

    private func save() {
        let dep = endpoint(from, fromInfo, time: withTimes ? departure : nil, dayOffset: 0)
        var arr = endpoint(to, toInfo, time: withTimes ? arrival : nil, dayOffset: arrivalNextDay ? 1 : 0)
        // a night flight entered without "next day": an arrival before the departure can only be the day after
        if let d = dep.scheduled, let a = arr.scheduled, a <= d {
            arr = endpoint(to, toInfo, time: arrival, dayOffset: (arrivalNextDay ? 1 : 0) + 1)
        }
        // Across the date line eastwards a flight lands on the day before it left (Auckland → Rarotonga). No single
        // flight takes more than a day: if the arrival is still after the departure a day earlier, that day is meant.
        if !arrivalNextDay, let d = dep.scheduled, let a = arr.scheduled, a.timeIntervalSince(d) > 86400 {
            arr = endpoint(to, toInfo, time: arrival, dayOffset: -1)
        }
        // without times: the flight counts as upcoming until its day is over
        let isFuture = (dep.scheduled ?? Calendar.current.startOfDay(for: date).addingTimeInterval(86400)) > Date()
        var f = Flight(number: FlightStore.normalizedNumber(number), date: Fmt.apiDate.string(from: date),
                       status: isFuture ? "Expected" : "Arrived", departure: dep, arrival: arr)
        f.airlineName = airline.isEmpty ? nil : airline
        f.seat = seat
        let code = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        f.bookingReference = code.isEmpty ? nil : code.uppercased()
        guard store.add(f, typed: true) else { return }
        onSaved?()
        dismiss()
    }
}
