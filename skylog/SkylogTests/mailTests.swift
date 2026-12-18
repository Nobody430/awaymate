import XCTest
import Security
@testable import Skylog

final class MailTests: XCTestCase {
    @MainActor
    func testFutureFlightFromLocalParserRequiresExplicitApproval() async throws {
        let candidate = FlightCandidate(number: "LX42", date: Date().addingTimeInterval(86400),
                                        source: "Test", airports: ["ZRH", "LHR"])
        let prepared = await MailWatcher.prepare(candidate, automatic: true)
        let result = try XCTUnwrap(prepared)
        XCTAssertEqual(result.flight.departure.code, "ZRH")
        XCTAssertEqual(result.flight.arrival.code, "LHR")
        XCTAssertFalse(result.addAutomatically)
        let unverified = await ImportView.manualFlight(candidate)
        XCTAssertNil(unverified)
    }

    func testCalendarEntryRequiresMatchingMarkerAndSelectedCalendar() {
        let flight = Flight(number: "LX42", date: "2030-02-01",
                            departure: FlightEndpoint(iata: "ZRH", gate: "E42"),
                            arrival: FlightEndpoint(iata: "LHR"), bookingReference: "PNR123",
                            notes: "Private note", seat: "47C")
        let entry = CalendarEntry(flight, departure: Date(), arrival: Date().addingTimeInterval(3600))
        XCTAssertTrue(entry.notes?.contains("E42") == true)
        for secret in ["PNR123", "Private note", "47C"] {
            XCTAssertFalse(entry.notes?.contains(secret) == true)
        }
        let key = flight.id.uuidString
        XCTAssertTrue(CalendarEntry.owns(entry.marker, key: key, calendar: "a", destination: "a"))
        XCTAssertFalse(CalendarEntry.owns(nil, key: key, calendar: "a", destination: "a"))
        XCTAssertFalse(CalendarEntry.owns(entry.marker, key: key, calendar: "b", destination: "a"))
        XCTAssertFalse(CalendarEntry.owns(entry.marker, key: "booking-" + key, calendar: "a", destination: "a"))
        XCTAssertFalse(CalendarEntry.owns(entry.marker, key: key, calendar: "", destination: ""))
        let hotel = TravelBooking(kind: .hotel, name: "Inn", city: "London", start: Date(), end: Date(),
                                  bookingReference: "REF42", access: "Door 7385", note: "Private")
        XCTAssertNil(CalendarEntry(hotel).notes)
    }

    func testKeychainUpdateDoesNotDeleteOrReplaceAfterFailure() {
        var calls: [String] = []
        func change(_ value: String?, update: OSStatus) -> Bool {
            Keychain.change(value, update: { calls.append("update"); return update },
                            add: { calls.append("add"); return errSecSuccess },
                            delete: { calls.append("delete"); return errSecInteractionNotAllowed })
        }
        XCTAssertFalse(change("new", update: errSecInteractionNotAllowed))
        XCTAssertEqual(calls, ["update"])
        calls.removeAll()
        XCTAssertTrue(change("new", update: errSecItemNotFound))
        XCTAssertEqual(calls, ["update", "add"])
        calls.removeAll()
        XCTAssertFalse(change(nil, update: errSecSuccess))
        XCTAssertEqual(calls, ["delete"])
    }

    func testUnreadableFileCannotBeOverwrittenOrSyncedAsEmpty() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "items.json")
        XCTAssertTrue(SafeFile.load([String].self, from: file, decoder: JSONDecoder()).writable)
        let damaged = Data("[\"partial\"".utf8)
        try damaged.write(to: file)
        let loaded = SafeFile.load([String].self, from: file, decoder: JSONDecoder())
        XCTAssertFalse(loaded.writable)
        XCTAssertTrue(loaded.locked)
        XCTAssertEqual(try Data(contentsOf: file), damaged)
    }

    @MainActor
    func testMailProgressWaitsForConfirmedSaves() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let before = PersistenceFailure.count
        PersistenceFailure.report()
        XCTAssertFalse(MailWatcher.commit(["mail"], checked: Date(), failuresBefore: before, defaults: defaults))
        XCTAssertNil(defaults.object(forKey: "processedMailIDs"))
        XCTAssertNil(defaults.object(forKey: "lastMailCheck"))
        XCTAssertTrue(MailWatcher.commit(["mail"], checked: Date(), failuresBefore: PersistenceFailure.count, defaults: defaults))
        XCTAssertEqual(defaults.stringArray(forKey: "processedMailIDs"), ["mail"])
        XCTAssertNotNil(defaults.object(forKey: "lastMailCheck"))
    }

    func testBookingsAndFlightsUseTheSameOwnerRules() {
        XCTAssertFalse(MailAI.matchesOwner(["Tom Obermeier"], forwarded: false, owner: "Tom Meier"))
        XCTAssertFalse(MailAI.matchesOwner(["Ella Meier"], forwarded: false, owner: "Tom Meier"))
        XCTAssertFalse(MailAI.matchesOwner(["Tom Meier"], forwarded: true, owner: ""))
        XCTAssertTrue(MailAI.matchesOwner(["MUELLER/TOM MR"], forwarded: true, owner: "Tom Müller"))
    }

    func testNextPageKeepsAccessTokenOnMicrosoftGraph() throws {
        XCTAssertNotNil(try OutlookMail.nextPage("https://graph.microsoft.com/v1.0/me/messages?$skip=15"))
        XCTAssertThrowsError(try OutlookMail.nextPage("https://graph.microsoft.com.example.org/"))
        XCTAssertThrowsError(try OutlookMail.nextPage("http://graph.microsoft.com/"))
        XCTAssertNil(try OutlookMail.nextPage(nil))
    }
}
