import WidgetKit
import SwiftUI
import ActivityKit

@main
struct SkylogWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextFlightWidget()
        TripCountdownWidget()
        FlightLiveActivity()
    }
}

private let accent = Color(red: 0.36, green: 0.62, blue: 1.0)

// MARK: - Home screen widget

struct NextFlightEntry: TimelineEntry {
    let date: Date
    let flight: WidgetFlight?
}

struct NextFlightProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextFlightEntry {
        NextFlightEntry(date: .now, flight: WidgetFlight(id: "x", number: "LX 1612", from: "ZRH", to: "LIS", fromCity: "Zürich",
                                                        toCity: "Lissabon", departure: .now.addingTimeInterval(7200),
                                                        arrival: .now.addingTimeInterval(18000), gate: "E42", terminal: "2",
                                                        status: String(localized: "Planmässig"), delayMinutes: 0))
    }

    func getSnapshot(in context: Context, completion: @escaping (NextFlightEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextFlightEntry>) -> Void) {
        // One entry per phase change, so the widget switches at departure and moves on after landing
        let now = Date()
        var entries = [entry(at: now)]
        if let f = entries[0].flight {
            for d in [f.departure, f.arrival.addingTimeInterval(30 * 60)] where d > now { entries.append(entry(at: d.addingTimeInterval(1))) }
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }

    private func entry(at date: Date = .now) -> NextFlightEntry {
        let next = SharedStore.read().filter { $0.arrival.addingTimeInterval(30 * 60) > date }.sorted { $0.departure < $1.departure }.first
        return NextFlightEntry(date: date, flight: next)
    }
}

struct NextFlightView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextFlightEntry

    var body: some View {
        if family == .accessoryInline {
            // one line above the clock
            if let f = entry.flight {
                let line = " \(f.number) \(f.from)→\(f.to) \(f.departure.formatted(date: .omitted, time: .shortened))" + (f.gate.map { " · \($0)" } ?? "")
                Text(Image(systemName: "airplane")) + Text(line)
            } else {
                Text(Image(systemName: "airplane")) + Text(" Kein Flug geplant")
            }
        } else if family == .accessoryRectangular {
            // compact block under the clock
            if let f = entry.flight {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(f.number) · \(f.from) → \(f.to)").font(.headline).lineLimit(1)
                    if f.departure > entry.date {
                        Text("Abflug \(f.departure, style: .relative)").font(.caption).lineLimit(1)
                    } else {
                        Text("Landung \(f.arrival.formatted(date: .omitted, time: .shortened))").font(.caption)
                    }
                    Text([f.delayMinutes >= 5 ? String(localized: "+\(f.delayMinutes) Min") : f.status, f.terminal.map { String(localized: "T\($0)") }, f.gate.map { String(localized: "Gate \($0)") }]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .containerBackground(for: .widget) { Color.clear }
            } else {
                Text("Kein Flug geplant").font(.caption)
                    .containerBackground(for: .widget) { Color.clear }
            }
        } else if let f = entry.flight {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(f.number).font(.caption.weight(.semibold))
                    Spacer()
                    Text(f.delayMinutes >= 5 ? String(localized: "+\(f.delayMinutes) Min") : f.status)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(f.delayMinutes >= 15 ? .red : f.delayMinutes >= 5 ? .orange : accent)
                }
                HStack {
                    Text(f.from).font(.title2.bold())
                    Image(systemName: "airplane").font(.caption).foregroundStyle(.secondary)
                    Text(f.to).font(.title2.bold())
                }
                if f.departure > entry.date {
                    Text("Abflug in").font(.caption2).foregroundStyle(.secondary)
                    Text(f.departure, style: .relative).font(.headline.monospacedDigit())
                } else {
                    Text("Landung").font(.caption2).foregroundStyle(.secondary)
                    ProgressView(timerInterval: f.departure...max(f.departure.addingTimeInterval(60), f.arrival), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(accent)
                }
                if family != .systemSmall {
                    HStack {
                        Text("\(f.departure.formatted(date: .abbreviated, time: .shortened))")
                        Spacer()
                        if let c = f.checkIn, f.departure > entry.date { Text("Check-in \(c)") }
                        if let t = f.terminal { Text("T\(t)") }
                        if let g = f.gate { Text("Gate \(g)").bold() }
                    }
                    .font(.caption)
                }
            }
            .containerBackground(for: .widget) { Color.black }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "airplane").font(.title)
                Text("Keine anstehenden Flüge").font(.caption).multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
            .containerBackground(for: .widget) { Color.black }
        }
    }
}

struct NextFlightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextFlight", provider: NextFlightProvider()) { entry in
            NextFlightView(entry: entry)
        }
        .configurationDisplayName("Nächster Flug")
        .description("Countdown, Gate und Status deines nächsten Flugs.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Trip countdown

struct TripCountdownEntry: TimelineEntry {
    let date: Date
    /// the trip under way, else the next one
    let trip: WidgetTrip?
    let running: Bool
    /// days until it starts, or (under way) the day of the trip and how many there are
    let days: Int
    let dayOfTrip: Int
    let totalDays: Int
}

struct TripCountdownProvider: TimelineProvider {
    func placeholder(in context: Context) -> TripCountdownEntry {
        TripCountdownEntry(date: .now, trip: WidgetTrip(name: "Lissabon", start: .now.addingTimeInterval(23 * 86400),
                                                          end: .now.addingTimeInterval(30 * 86400), flights: 2),
                           running: false, days: 23, dayOfTrip: 0, totalDays: 8)
    }

    func getSnapshot(in context: Context, completion: @escaping (TripCountdownEntry) -> Void) {
        completion(entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TripCountdownEntry>) -> Void) {
        // the numbers change at midnight: one entry for each of the next days
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let entries = [entry(at: .now)] + (1...7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }.map { entry(at: $0) }
        completion(Timeline(entries: entries, policy: .after(cal.date(byAdding: .day, value: 1, to: today) ?? .now.addingTimeInterval(86400))))
    }

    private func entry(at date: Date) -> TripCountdownEntry {
        let cal = Calendar.current
        let day = cal.startOfDay(for: date)
        let days = { (a: Date, b: Date) in cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0 }
        // (a trip's days are calendar days, the same wherever the phone is – see TripDay)
        let trips = SharedStore.readTrips().filter { $0.endDay >= day }.sorted { $0.startDay < $1.startDay }
        if let now = trips.first(where: { $0.startDay <= day }) {
            return TripCountdownEntry(date: date, trip: now, running: true, days: 0,
                                      dayOfTrip: days(now.startDay, day) + 1, totalDays: days(now.startDay, now.endDay) + 1)
        }
        if let next = trips.first {
            return TripCountdownEntry(date: date, trip: next, running: false, days: days(day, next.startDay),
                                      dayOfTrip: 0, totalDays: days(next.startDay, next.endDay) + 1)
        }
        return TripCountdownEntry(date: date, trip: nil, running: false, days: 0, dayOfTrip: 0, totalDays: 0)
    }
}

struct TripCountdownView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TripCountdownEntry

    private var dates: String {
        guard let t = entry.trip else { return "" }
        return "\(t.startDay.formatted(.dateTime.day().month(.abbreviated))) – \(t.endDay.formatted(.dateTime.day().month(.abbreviated)))"
    }
    private var bigNumber: String { entry.running ? "\(entry.dayOfTrip)" : "\(entry.days)" }
    private var caption: String {
        if entry.running { return String(localized: "Tag \(entry.dayOfTrip) von \(entry.totalDays)") }
        switch entry.days {
        case 0: return String(localized: "Heute geht es los")
        case 1: return String(localized: "Morgen geht es los")
        default: return String(localized: "Noch \(entry.days) Tage")
        }
    }
    private var progress: Double { entry.totalDays > 0 ? min(1, Double(entry.dayOfTrip) / Double(entry.totalDays)) : 0 }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let t = entry.trip {
                Text(Image(systemName: entry.running ? "suitcase.rolling.fill" : "calendar")) + Text(" \(t.name): \(caption)")
            } else {
                Text(Image(systemName: "suitcase")) + Text(" Keine Reise geplant")
            }
        case .accessoryCircular:
            if entry.trip != nil {
                if entry.running {
                    Gauge(value: progress) { Image(systemName: "suitcase.rolling.fill") } currentValueLabel: { Text(bigNumber) }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .containerBackground(for: .widget) { Color.clear }
                } else {
                    VStack(spacing: 0) {
                        Text(bigNumber).font(.title2.bold().monospacedDigit()).minimumScaleFactor(0.5)
                        Text(entry.days == 1 ? String(localized: "Tag") : String(localized: "Tage")).font(.caption2)
                    }
                    .containerBackground(for: .widget) { Color.clear }
                }
            } else {
                Image(systemName: "suitcase").font(.title2).containerBackground(for: .widget) { Color.clear }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                if let t = entry.trip {
                    Text(t.name).font(.headline).lineLimit(1)
                    Text(caption).font(.caption).lineLimit(1)
                    if entry.running { ProgressView(value: progress).tint(.primary) } else { Text(dates).font(.caption2).lineLimit(1) }
                } else {
                    Text("Keine Reise geplant").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }
        default:
            Group {
                if let t = entry.trip {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(entry.running ? String(localized: "Unterwegs") : String(localized: "Nächste Reise"),
                              systemImage: entry.running ? "suitcase.rolling.fill" : "calendar")
                            .font(.caption2.weight(.semibold)).foregroundStyle(accent)
                        Text(t.name).font(.headline).lineLimit(2).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if !entry.running && entry.days > 1 {
                            Text(bigNumber).font(.system(size: family == .systemSmall ? 44 : 52, weight: .bold, design: .rounded).monospacedDigit())
                                .minimumScaleFactor(0.5).lineLimit(1)
                            Text("Tage bis zur Abreise").font(.caption2).foregroundStyle(.secondary)
                        } else {
                            Text(caption).font(.title3.bold()).minimumScaleFactor(0.6).lineLimit(2)
                            if entry.running {
                                ProgressView(value: progress).tint(accent)
                            }
                        }
                        if family != .systemSmall {
                            HStack {
                                Text(dates)
                                Spacer()
                                if t.flights > 0 { Text(t.flights == 1 ? String(localized: "1 Flug") : String(localized: "\(t.flights) Flüge")) }
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "suitcase").font(.title)
                        Text("Keine Reise geplant").font(.caption).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.14, green: 0.21, blue: 0.37), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }
}

struct TripCountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TripCountdown", provider: TripCountdownProvider()) { entry in
            TripCountdownView(entry: entry)
        }
        .configurationDisplayName("Countdown zur Reise")
        .description("Wie viele Tage es noch bis zur nächsten Reise sind – und unterwegs, der wievielte Tag es ist.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Live Activity

struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            LockScreenFlightView(context: context)
                .padding()
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading) {
                        Text(context.attributes.from).font(.title2.bold())
                        Text(airportTime(context.state.departure, context.attributes.fromTZ)).font(.caption)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing) {
                        Text(context.attributes.to).font(.title2.bold())
                        Text(airportTime(context.state.arrival, context.attributes.toTZ)).font(.caption)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.attributes.flightNumber).font(.caption.bold())
                        let late = context.state.delayMinutes >= 5 && !context.state.inAir && !context.state.isLanded
                        Text(late ? String(localized: "+\(context.state.delayMinutes) Min") : context.state.status)
                            .font(.caption2).foregroundStyle(late ? .orange : accent)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FlightProgressRow(state: context.state)
                }
            } compactLeading: {
                HStack(spacing: 2) {
                    Image(systemName: "airplane").foregroundStyle(accent)
                    Text(context.attributes.to).font(.caption.bold())
                }
            } compactTrailing: {
                Countdown(target: context.state.inAir || context.state.departure < Date() ? context.state.arrival : context.state.departure,
                          overdue: context.state.isLanded ? "✓" : String(localized: "jetzt"))
                    .monospacedDigit()
                    .frame(maxWidth: 52)
                    .font(.caption)
            } minimal: {
                Image(systemName: "airplane").foregroundStyle(accent)
            }
        }
    }
}

struct LockScreenFlightView: View {
    let context: ActivityViewContext<FlightActivityAttributes>

    var body: some View {
        let s = context.state
        VStack(spacing: 8) {
            HStack {
                Text(context.attributes.flightNumber).font(.subheadline.bold())
                Spacer()
                let showDelay = s.delayMinutes >= 5 && !s.inAir && !s.isLanded
                Text(showDelay ? String(localized: "Verspätet · +\(s.delayMinutes) Min") : s.status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(!showDelay ? (s.isLanded ? .green : accent) : s.delayMinutes >= 15 ? .red : .orange)
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(context.attributes.from).font(.title.bold())
                    Text(airportTime(s.departure, context.attributes.fromTZ))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(delayColor(s.delayMinutes))
                    Text(delayText(s.delayMinutes)).font(.caption2).foregroundStyle(delayColor(s.delayMinutes))
                }
                Spacer()
                VStack {
                    let now = Date()
                    let landed = s.isLanded
                    if landed {
                        Text("Gelandet").font(.caption2).foregroundStyle(.secondary)
                        Text(airportTime(s.arrival, context.attributes.toTZ)).font(.headline)
                    } else if s.departure > now && !s.inAir {
                        Text("Abflug in").font(.caption2).foregroundStyle(.secondary)
                        Countdown(target: s.departure, overdue: String(localized: "jetzt")).font(.headline.monospacedDigit())
                    } else if let touchdown = s.landing, touchdown > now {
                        // in the air: count down to the touch-down (what the screen in the plane shows)
                        Text("Landung in").font(.caption2).foregroundStyle(.secondary)
                        Countdown(target: touchdown, overdue: String(localized: "jetzt")).font(.headline.monospacedDigit())
                    } else if s.arrival > now {
                        // no touch-down time, or already on the ground and taxiing: count down to the gate
                        Text(s.landing == nil || context.isStale ? String(localized: "Ankunft in") : String(localized: "Am Gate in")).font(.caption2).foregroundStyle(.secondary)
                        Countdown(target: s.arrival, overdue: String(localized: "jetzt")).font(.headline.monospacedDigit())
                    } else {
                        Text("Ankunft").font(.caption2).foregroundStyle(.secondary)
                        Text(airportTime(s.arrival, context.attributes.toTZ)).font(.headline)
                    }
                }
                .multilineTextAlignment(.center)
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(context.attributes.to).font(.title.bold())
                    Text(airportTime(s.arrival, context.attributes.toTZ))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(s.arrivalDelay.map(delayColor) ?? .white)
                    if let d = s.arrivalDelay {
                        Text(delayText(d)).font(.caption2).foregroundStyle(delayColor(d))
                    }
                }
            }
            FlightProgressRow(state: s)
            if let line = s.inbound {
                HStack(spacing: 6) {
                    Image(systemName: "airplane.arrival")
                    Text(line).lineLimit(1)
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(s.inboundWarn == true ? .orange : .secondary)
            }
        }
        .foregroundStyle(.white)
    }
}

/// "Pünktlich" / "49 Min. später" / "16 Min. früher"
func delayText(_ minutes: Int) -> String {
    if minutes >= 5 { return String(localized: "\(minutes) Min. später") }
    if minutes <= -5 { return String(localized: "\(-minutes) Min. früher") }
    return String(localized: "Pünktlich")
}

extension FlightActivityAttributes.ContentState {
    /// Landed flag; falls back to the German status label because a server may still send only that.
    var isLanded: Bool { landed ?? (status == "Gelandet") }
}

func delayColor(_ minutes: Int) -> Color {
    minutes >= 15 ? .red : minutes >= 5 ? .orange : .green
}

struct FlightProgressRow: View {
    let state: FlightActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 4) {
            if state.inAir {
                ProgressView(timerInterval: state.departure...max(state.departure.addingTimeInterval(60), state.arrival), countsDown: false) {
                    EmptyView()
                } currentValueLabel: { EmptyView() }
                .tint(accent)
            }
            HStack {
                if let c = state.checkIn, !state.inAir, !state.isLanded { Label("Check-in \(c)", systemImage: "person.crop.rectangle") }
                if let t = state.terminal { Text("Terminal \(t)") }
                if let g = state.gate { Text("Gate \(g)").bold() }
                Spacer()
                // airlines publish early guesses – show the belt only once airborne / landed
                if let b = state.belt, state.inAir || state.isLanded { Label("Band \(b)", systemImage: "suitcase.rolling") }
            }
            .font(.caption)
        }
    }
}

/// Countdown that never builds an invalid time range (a past target crashed the Live Activity).
struct Countdown: View {
    let target: Date
    var overdue: String

    var body: some View {
        let now = Date()
        if target > now {
            Text(timerInterval: now...target, countsDown: true)
        } else {
            Text(overdue)
        }
    }
}
