import XCTest
@testable import Skylog

final class TripDayTests: XCTestCase {
    func testStoredDaySurvivesDateLine() throws {
        let noon = Date(timeIntervalSince1970: 43200)
        let east = try XCTUnwrap(TimeZone(secondsFromGMT: 14 * 3600))
        XCTAssertEqual(TripDay.index(noon, in: east), 1)
        XCTAssertEqual(TripDay.index(noon), 0)
        XCTAssertEqual(TripDay.key(TripDay.index(noon)), "1970-01-01")
    }
}
