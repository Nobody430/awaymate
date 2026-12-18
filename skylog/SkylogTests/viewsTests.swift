import XCTest
import CoreLocation
@testable import Skylog

final class ViewsTests: XCTestCase {
    func testTimelineVisitsAcrossABorderDoNotShareCountryOrCountPaths() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let json = #"[{"visit":{"point":"geo:40,9.99"}},{"visit":{"point":"40°, 10.01°"}},{"timelinePath":[{"point":"geo:40,10.1"}]}]"#
        try Data(json.utf8).write(to: file)
        let result = try TimelineImport.scan(file, outlines: [
            "AA": [[39, 9, 39, 10, 41, 10, 41, 9]], "BB": [[39, 10, 39, 11, 41, 11, 41, 10]]
        ])
        XCTAssertEqual(result.countries, ["AA": 1, "BB": 1])
    }

    func testYearBoundaryUsesEachNightsOwnDateAndKeepsBookingEditable() {
        let jan1 = 19723 // 2024-01-01
        let stay = TravelBooking(kind: .hotel, name: "Test", city: "Bern",
                                 start: Date(timeIntervalSince1970: Double(jan1 - 1) * 86400),
                                 end: Date(timeIntervalSince1970: Double(jan1 + 2) * 86400))
        let old = StayStats(bookings: [stay], trips: [], year: 2023, cutoff: nil)
        let new = StayStats(bookings: [stay], trips: [], year: 2024, cutoff: nil)
        XCTAssertEqual(old.totalNights, 1)
        XCTAssertEqual(old.monthsOfYear[11], 1)
        XCTAssertEqual(new.totalNights, 2)
        XCTAssertEqual(new.monthsOfYear[0], 2)
        XCTAssertEqual(new.stays.first, stay)
        XCTAssertEqual(StayStats(bookings: [stay], trips: [], year: 2024, cutoff: jan1 + 1).totalNights, 1)
        XCTAssertEqual(YearReview.days(in: 2024).count, 366)
        XCTAssertEqual(YearReview.days(in: 2023).count, 365)
    }

    func testDelayedNewYearFlightUsesSameDateForMonthAndYear() {
        let midnight = Date(timeIntervalSince1970: 1704067200)
        let departure = FlightEndpoint(timeZone: "UTC", scheduled: midnight.addingTimeInterval(-600), revised: midnight.addingTimeInterval(600))
        let flight = Flight(number: "AA1", date: "2023-12-31", departure: departure, arrival: FlightEndpoint())
        XCTAssertEqual(YearReview.year(of: flight), 2023)
        XCTAssertEqual(FlightStats(flights: [flight]).monthsOfYear[11], 1)
    }

    func testDuplicatePlanTitlesAndStalePositions() {
        let first = TripPlan.Item(time: "", title: "Test", description: "", kind: "food", address: "A")
        var second = first
        second.address = "B"
        var plan = TripPlan.empty
        plan.days = [.init(date: "2026-10-25", title: "", items: [first, second])]
        let spot = PlanSpot(plan: plan, day: 0, item: 1)
        XCTAssertTrue(spot.matches(plan))
        plan.days[0].items.reverse()
        XCTAssertFalse(spot.matches(plan))
        plan.days.removeAll()
        XCTAssertFalse(spot.matches(plan))
    }

    func testWeatherKeepsNullHoursInPlaceAndNeverSubstitutesPreviousHour() {
        let hourly: [String: Any] = ["temperature_2m": [NSNull(), 14.0] as [Any], "weather_code": [NSNull(), 95] as [Any]]
        XCTAssertNil(Weather.hourly(hourly, hour: 0))
        XCTAssertEqual(Weather.hourly(hourly, hour: 1)?.temperature, 14)
        XCTAssertEqual(Weather.hourly(hourly, hour: 1)?.isRough, true)
        XCTAssertNil(Weather.hourly(hourly, hour: 2))
    }

    @MainActor
    func testCampIsNotExtendedAfterManualEnd() {
        let now = TravelBooking.stored(day: Date())
        let entry = TravelBooking(kind: .hotel, name: "Test", city: "Bern", start: now.addingTimeInterval(-86400),
                                  end: now, camp: "site", lat: 46.95, lon: 7.44)
        let here = CLLocation(latitude: 46.95, longitude: 7.44)
        XCTAssertTrue(CampLog.canExtend(entry, at: here, endedAfter: nil))
        XCTAssertFalse(CampLog.canExtend(entry, at: here, endedAfter: entry.id.uuidString))
    }

    @MainActor
    func testConnectorOnlyConfirmsAnAppliedMatchingReply() {
        let reply = Data(#"{"ok":true,"applied":true,"on":false,"needsPassword":false}"#.utf8)
        XCTAssertNil(AssistantConnector.replyError(reply, requestedOn: false))
        XCTAssertNotNil(AssistantConnector.replyError(reply, requestedOn: true))
        XCTAssertNotNil(AssistantConnector.replyError(Data("{}".utf8), requestedOn: false))
        let stale = Data(#"{"ok":true,"applied":false,"on":true,"needsPassword":false}"#.utf8)
        XCTAssertNotNil(AssistantConnector.replyError(stale, requestedOn: true))
    }

    func testCalendarOmitsPrivateFieldsAndEscapesMultilineNames() {
        let start = Date(timeIntervalSince1970: 1704067200)
        let trip = Trip(name: "Test", start: start, end: start, packing: [])
        let stay = TravelBooking(kind: .hotel, name: "Hotel\r\nBEGIN:VEVENT", city: "Test", start: start,
                                 end: start, bookingReference: "PRIVATE", access: "PRIVATE", note: "PRIVATE")
        let file = TripCalendarFile.make(trip: trip, flights: [], bookings: [stay])
        XCTAssertFalse(file.text.contains("PRIVATE"))
        XCTAssertEqual(file.text.components(separatedBy: "\r\nBEGIN:VEVENT").count, 2)
        XCTAssertTrue(file.text.contains("DTEND;VALUE=DATE:20240102"))
    }

    func testTwoSharesWithSameNameCannotReplaceOneAnother() throws {
        let name = "../A/B:" + String(repeating: "🏕", count: 120)
        let a = try TripExport.url(title: name, suffix: "ics")
        defer { try? FileManager.default.removeItem(at: a.deletingLastPathComponent()) }
        let b = try TripExport.url(title: name, suffix: "ics")
        defer { try? FileManager.default.removeItem(at: b.deletingLastPathComponent()) }
        XCTAssertNotEqual(a, b)
        XCTAssertLessThan(a.lastPathComponent.utf8.count, 255)
        try Data("one".utf8).write(to: a)
        try Data("two".utf8).write(to: b)
        XCTAssertEqual(try Data(contentsOf: a), Data("one".utf8))
    }

    @MainActor
    func testGapsInAccommodationsMergeOverlappingAndAdjacentBookings() {
        let start = TripDay.today + 10
        func day(_ offset: Int) -> Date { Date(timeIntervalSince1970: Double(start + offset) * 86400) }
        let trip = Trip(name: "Test", start: TripDay.stored(start), end: TripDay.stored(start + 10), packing: [])
        let bookings = [
            TravelBooking(kind: .hotel, name: "A", city: "", start: day(1), end: day(4)),
            TravelBooking(kind: .hotel, name: "B", city: "", start: day(2), end: day(3)),
            TravelBooking(kind: .train, name: "C", city: "", start: day(4), end: day(5)),
            TravelBooking(kind: .bus, name: "D", city: "", start: day(5), end: day(10), cancelled: true)
        ]
        let issues = TripCheck.issues(trip: trip, flights: [], bookings: bookings).filter { $0.since != nil }
        XCTAssertEqual(issues.map(\.id), ["night-\(start + 1)", "night-\(start + 10)"])
        XCTAssertEqual(issues.compactMap(\.since), [start, start + 5])
    }

    func testQuarterHourOffsetRetainsBothDigits() {
        let offset = CountryInfo.offset(minutes: 345)
        let quarter = (5.75).formatted(.number.precision(.fractionLength(2)))
        XCTAssertEqual(offset, "+\(quarter) h")
    }

    @MainActor
    func testSouthernPlaceKeepsFiniteMapScale() {
        let place = CLLocationCoordinate2D(latitude: -79, longitude: -175)
        let bounds = DotWorldMap(lit: [], places: [place]).bounds()
        XCTAssertLessThan(bounds.south, place.latitude)
        XCTAssertGreaterThan(bounds.north, place.latitude)
        XCTAssertLessThan(bounds.west, place.longitude)
    }

    func testCountryCountsIgnoreUnknownOrEmptyValues() {
        let flight = Flight(number: "AA1", date: "2023-12-31", departure: FlightEndpoint(countryCode: "  "),
                            arrival: FlightEndpoint(countryCode: "de"))
        XCTAssertEqual(FlightStats(flights: [flight]).countries, Set(["DE"]))
        XCTAssertEqual(Countries.visits([flight]).map(\.code), ["DE"])
    }
}
