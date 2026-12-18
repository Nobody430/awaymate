import SwiftUI
import MapKit

/// Shows how to get from the airport to the booked hotel (after landing) and from the hotel to the airport (departure day).
struct HotelRouteCard: View {
    let flight: Flight
    @Environment(FlightStore.self) private var store
    @State private var toHotel: Leg?
    @State private var fromHotel: Leg?
    private struct RouteKey: Equatable {
        let flight: UUID
        let departure: Date?
        let arrival: Date?
        let inAir: Bool
        let finished: Bool
        let before: TravelBooking?
        let after: TravelBooking?
    }

    private var routeKey: RouteKey {
        RouteKey(flight: flight.id, departure: flight.departure.best, arrival: flight.arrival.best,
                 inAir: flight.isInAir, finished: flight.normalizedStatus.isFinal,
                 before: HotelRoute.hotel(before: flight, flights: store.flights),
                 after: HotelRoute.hotel(after: flight, flights: store.flights))
    }

    struct Leg {
        let hotel: TravelBooking
        let item: MKMapItem?
        let times: HotelRoute.Times
    }

    var body: some View {
        VStack(spacing: 0) {
            if toHotel != nil || fromHotel != nil {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Unterkunft", systemImage: "bed.double.fill").font(.headline)
                    if let fromHotel { legView(fromHotel, outbound: true) }
                    if let toHotel { legView(toHotel, outbound: false) }
                    Text("Reisezeiten geschätzt, ohne Gewähr.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .task(id: routeKey) { await load() }
    }

    @ViewBuilder
    private func legView(_ leg: Leg, outbound: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(outbound ? String(localized: "Vom Hotel zum Flughafen \(flight.departure.code)") : String(localized: "Vom Flughafen \(flight.arrival.code) zum Hotel"))
                .font(.caption).foregroundStyle(.secondary)
            Text(leg.hotel.name).font(.subheadline.bold())
            if !leg.hotel.address.isEmpty {
                Text(leg.hotel.address).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 14) {
                if let t = leg.times.transit { chip("tram.fill", String(localized: "ÖV \(Fmt.duration(Int(t / 60)))")) }
                if let t = leg.times.car { chip("car.fill", String(localized: "Taxi \(Fmt.duration(Int(t / 60)))")) }
                if let t = leg.times.walk { chip("figure.walk", Fmt.duration(Int(t / 60))) }
                if let d = leg.times.distanceKm { chip("ruler", Fmt.km(d)) }
            }
            .font(.caption)
            if outbound, let dep = flight.departure.best, let travel = leg.times.transit ?? leg.times.car {
                let leave = dep.addingTimeInterval(-Double(AirportBuffer.minutes(for: flight)) * 60 - travel - 10 * 60)
                Text("Losgehen spätestens \(Fmt.time(leave, flight.departure.tz)) (\(AirportBuffer.label(AirportBuffer.minutes(for: flight))) vor Abflug am Flughafen)")
                    .font(.subheadline).foregroundStyle(Theme.accent)
            }
            if outbound, let dep = flight.departure.best, Calendar.current.isDate(leg.hotel.endDay, inSameDayAs: dep) {
                Text("Check-out am Abflugtag – Gepäckaufbewahrung im Hotel fragen, falls der Flug spät ist.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if leg.item != nil, (outbound ? flight.departure : flight.arrival).coordinate != nil {
                Button { openRoute(leg, outbound: outbound) } label: {
                    Label("Route öffnen", systemImage: "arrow.triangle.turn.up.right.diamond")
                }
                .buttonStyle(.bordered).font(.caption)
            }
        }
    }

    private func chip(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon).labelStyle(.titleAndIcon)
    }

    private func load() async {
        fromHotel = nil
        toHotel = nil
        let arrHotel = HotelRoute.hotel(after: flight, flights: store.flights)
        let depHotel = HotelRoute.hotel(before: flight, flights: store.flights)
        if let h = arrHotel, flight.arrival.best.map({ $0 > Date().addingTimeInterval(-12 * 3600) }) ?? true {
            let item = await HotelRoute.locate(h, near: flight.arrival.coordinate)
            var times = HotelRoute.Times()
            if let item, let ap = HotelRoute.airportItem(flight.arrival) {
                times = await HotelRoute.times(from: ap, to: item, departAt: flight.arrival.best?.addingTimeInterval(30 * 60))
            }
            guard !Task.isCancelled else { return }
            toHotel = item == nil && flight.arrival.coordinate != nil ? nil : Leg(hotel: h, item: item, times: times)
        } else { toHotel = nil }
        if let h = depHotel, !flight.isInAir, !flight.normalizedStatus.isFinal {
            let item = await HotelRoute.locate(h, near: flight.departure.coordinate)
            var times = HotelRoute.Times()
            if let item, let ap = HotelRoute.airportItem(flight.departure), let dep = flight.departure.best {
                times = await HotelRoute.times(from: item, to: ap,
                                               arriveBy: dep.addingTimeInterval(-Double(AirportBuffer.minutes(for: flight)) * 60))
            }
            guard !Task.isCancelled else { return }
            fromHotel = item == nil && flight.departure.coordinate != nil ? nil : Leg(hotel: h, item: item, times: times)
        } else { fromHotel = nil }
        if let travel = fromHotel?.times.transit ?? fromHotel?.times.car {
            HotelRoute.noteTravel(travel, for: flight, flights: store.flights)
        }
        HotelRoute.scheduleReminders(for: flight, flights: store.flights)
    }

    /// The route between hotel and airport in the map app the user chose.
    private func openRoute(_ leg: Leg, outbound: Bool) {
        guard let airport = HotelRoute.airportItem(outbound ? flight.departure : flight.arrival) else { return }
        guard let hotel = leg.item else { return }
        if outbound { Maps.route(from: hotel, to: airport, mode: .transit) } else { Maps.route(from: airport, to: hotel, mode: .transit) }
    }
}
