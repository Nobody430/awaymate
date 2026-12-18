import SwiftUI

struct DestinationCard: View {
    let flight: Flight
    @State private var weather: Weather.Forecast?
    @State private var rate: Double?

    private struct Lookup: Equatable {
        let arrival: FlightEndpoint
        let homeCurrency: String
    }

    private var info: CountryInfo.Info? { CountryInfo.info(flight.arrival.countryCode) }
    /// The user's own country: the one of the home airport, otherwise the iPhone's region.
    static var homeCountry: String? {
        if let code = UserDefaults.standard.string(forKey: "homeAirport"), code.count == 3,
           let c = AirportLookup.bundledInfo(code)?.countryCode, !c.isEmpty { return c.uppercased() }
        return Locale.current.region?.identifier
    }
    private var home: CountryInfo.Info? { CountryInfo.info(Self.homeCountry) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("In \(flight.arrival.displayCity)", systemImage: "mappin.and.ellipse").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                InfoTile(title: String(localized: "Ortszeit"), value: localTime, icon: "clock")
                InfoTile(title: String(localized: "Zeitverschiebung"), value: offset, icon: "globe")
                if let w = weather {
                    InfoTile(title: String(localized: "Wetter bei Ankunft"),
                             value: "\(Fmt.degrees(w.temperature))°" + (w.precipitationChance.map { " · \($0)% 💧" } ?? ""),
                             icon: w.symbol)
                }
                if let info, info.currency != FX.home {
                    InfoTile(title: "1 \(FX.home) =", value: rate.map { "\($0.formatted(.number.precision(.significantDigits(3...5)))) \(info.currency)" } ?? info.currency,
                             icon: "banknote")
                }
                if let info, info.plugs != home?.plugs {
                    InfoTile(title: String(localized: "Steckdose"), value: String(localized: "Typ \(info.plugs) · \(info.voltage) V"), icon: "powerplug")
                }
            }
            if let info, let home, abs(info.voltage - home.voltage) >= 50 {
                Text("Achtung: \(info.voltage) V statt \(home.voltage) V wie zu Hause – Ladegeräte sind meist ok, Föhn und Glätteisen oft nicht.")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .task(id: Lookup(arrival: flight.arrival, homeCurrency: FX.home)) {
            weather = nil
            rate = nil
            if let lat = flight.arrival.lat, let lon = flight.arrival.lon, let arr = flight.arrival.best {
                let forecast = try? await Weather.forecast(lat: lat, lon: lon, at: arr)
                guard !Task.isCancelled else { return }
                weather = forecast
            }
            if let c = info?.currency, c != FX.home, let value = try? await FX.perHome(c), !Task.isCancelled { rate = value }
        }
    }

    private var localTime: String {
        Fmt.time(Date(), flight.arrival.tz)
    }

    private var offset: String {
        // at arrival time, not today (daylight-saving changes)
        let at = flight.arrival.best ?? Date()
        let diff = (flight.arrival.tz.secondsFromGMT(for: at) - TimeZone.current.secondsFromGMT(for: at)) / 60
        return CountryInfo.offset(minutes: diff)
    }
}

/// Step-by-step plan for the travel day.
struct TravelDayCard: View {
    let flight: Flight
    @AppStorage(AirportBuffer.key) private var bufferSetting = 0

    struct Step: Identifiable {
        var id: String { title }
        let time: Date
        let title: String
        let icon: String
        let tz: TimeZone
    }

    private var steps: [Step] {
        guard let dep = flight.departure.best else { return [] }
        let buffer = AirportBuffer.minutes(for: flight)
        let longHaul = (flight.computedDistanceKm ?? 0) > 3500
        let dtz = flight.departure.tz, atz = flight.arrival.tz
        var s: [Step] = [
            Step(time: dep.addingTimeInterval(-Double(buffer) * 60), title: String(localized: "Am Flughafen sein"), icon: "building.2", tz: dtz),
            Step(time: dep.addingTimeInterval(longHaul ? -60 * 60 : -40 * 60), title: String(localized: "Gepäckaufgabe schliesst (ca.)"), icon: "suitcase", tz: dtz),
            Step(time: dep.addingTimeInterval(longHaul ? -50 * 60 : -30 * 60), title: String(localized: "Boarding") + (flight.departure.gate.map { String(localized: " · Gate \($0)") } ?? ""), icon: "person.wave.2", tz: dtz),
            Step(time: dep, title: String(localized: "Abflug \(flight.departure.code)"), icon: "airplane.departure", tz: dtz),
        ]
        if let arr = flight.arrival.best {
            s.append(Step(time: arr, title: String(localized: "Landung \(flight.arrival.code)"), icon: "airplane.arrival", tz: atz))
            s.append(Step(time: arr.addingTimeInterval(30 * 60), title: String(localized: "Gepäck") + (flight.arrival.baggageBelt.map { String(localized: " · Band \($0)") } ?? ""), icon: "suitcase.rolling", tz: atz))
        }
        return s
    }

    var body: some View {
        if !flight.isPast, flight.normalizedStatus != .canceled, let dep = flight.departure.best, dep.timeIntervalSinceNow < 3 * 86400 {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Reisetag", systemImage: "list.bullet.clipboard").font(.headline)
                    Spacer()
                    Menu {
                        Picker("Am Flughafen", selection: $bufferSetting) {
                            ForEach(AirportBuffer.choices, id: \.self) { m in
                                Text(m == 0 ? String(localized: "Automatisch (\(AirportBuffer.label(AirportBuffer.recommended(flight))))") : String(localized: "\(AirportBuffer.label(m)) vorher")).tag(m)
                            }
                        }
                    } label: {
                        Text("\(AirportBuffer.label(AirportBuffer.minutes(for: flight))) vorher").font(.caption)
                    }
                }
                ForEach(steps) { step in
                    HStack(spacing: 12) {
                        Image(systemName: step.icon)
                            .frame(width: 30, height: 30)
                            .background((step.time < Date() ? Color.gray : Theme.accent).opacity(0.2), in: Circle())
                        Text(step.title).strikethrough(step.time < Date())
                        Spacer()
                        Text(Fmt.time(step.time, step.tz)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                Text("Zeiten in Ortszeit. Gepäck- und Boardingzeiten sind Richtwerte – Angaben der Airline beachten.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

struct LiveActivityButton: View {
    let flight: Flight
    @State private var running = false

    var body: some View {
        if !flight.isPast && !flight.normalizedStatus.isFinal {
            Button {
                Task {
                    if running { await LiveFlight.stop(flight) } else { LiveFlight.start(flight) }
                    running = LiveFlight.isRunning(flight)
                }
            } label: {
                Label(running ? String(localized: "Live-Aktivität beenden") : String(localized: "Auf Sperrbildschirm verfolgen"),
                      systemImage: running ? "stop.circle" : "livephoto")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .onAppear { running = LiveFlight.isRunning(flight) }
        }
    }
}
