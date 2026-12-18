import SwiftUI
import Charts

struct FlightStats {
    let flights: [Flight]

    var count: Int { flights.count }
    var distance: Double { flights.compactMap(\.computedDistanceKm).reduce(0, +) }
    /// Flights without times are estimated from the distance (≈ 800 km/h + 30 min)
    var minutes: Int {
        flights.reduce(0) { sum, f in
            sum + (f.durationMinutes ?? f.computedDistanceKm.map { Safe.int($0 / 800 * 60) + 30 } ?? 0)
        }
    }
    var airports: Set<String> { Set(flights.flatMap { [$0.departure.code, $0.arrival.code] }.filter { $0 != "???" }) }
    var countries: Set<String> { Set(flights.flatMap { [$0.departure.countryCode, $0.arrival.countryCode] }.compactMap(Countries.code)) }
    var longest: Flight? { flights.max { ($0.computedDistanceKm ?? 0) < ($1.computedDistanceKm ?? 0) } }

    func top(_ key: (Flight) -> [String?], limit: Int = 5) -> [(String, Int)] {
        var counts: [String: Int] = [:]
        for f in flights { for k in key(f).compactMap({ $0 }) where !k.isEmpty { counts[k, default: 0] += 1 } }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(limit).map { ($0.key, $0.value) }
    }

    var monthly: [(month: Date, count: Int)] {
        let cal = YearReview.calendar
        var counts: [Date: Int] = [:]
        for f in flights {
            guard let day = localDeparture(f), let year = day.year, let month = day.month else { continue }
            if let m = cal.date(from: DateComponents(year: year, month: month)) { counts[m, default: 0] += 1 }
        }
        return counts.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}
