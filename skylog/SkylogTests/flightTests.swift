import XCTest
@testable import Skylog

final class FlightTests: XCTestCase {
    private func sample(_ number: String = "LX 92") -> Flight {
        Flight(number: number, date: "2025-01-12",
               departure: FlightEndpoint(iata: "ZRH", lat: 47.46, lon: 8.55, scheduled: Date(timeIntervalSince1970: 1_736_676_000)),
               arrival: FlightEndpoint(iata: "GRU", lat: -23.44, lon: -46.47))
    }

    private func seed(_ flights: [Flight]) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(flights).write(to: directory.appending(path: "flights.json"))
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    @MainActor
    func testSharedJSONExcludesFreeTextAndCanBeReadBack() async throws {
        var a = sample()
        a.notes = "PRIVATEALONE\nhttps://example.org/PRIVATEPAGE"
        a.seat = "PRIVATESEAT"
        a.airlineName = "PRIVATEAIRLINE"
        a.log("PRIVATELOG")
        var b = sample("LH 1")
        b.date = "2025-01-13"
        b.departure.scheduled = nil
        b.notes = "first line\nPRIVATEDIFFERENT"
        b.bookingReference = "PRIVATEBOOKING"
        b.shareToken = "PRIVATELINK"
        let store = FlightStore(directory: try seed([a, b]))
        let file = try XCTUnwrap(store.exportURL())
        defer { try? FileManager.default.removeItem(at: file) }
        let data = try Data(contentsOf: file)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("PRIVATE"))
        let destination = try seed([])
        let receiver = FlightStore(directory: destination)
        XCTAssertEqual(try receiver.importFlights(from: file), 2)
        XCTAssertEqual(try receiver.importFlights(from: file), 0)
        let restored = FlightStore(directory: destination).flights
        XCTAssertEqual(restored.map(\.number), [a.number, b.number])
        XCTAssertEqual(restored.first?.departure.scheduled, a.departure.scheduled)
        XCTAssertTrue(restored.allSatisfy { $0.notes.isEmpty && $0.seat.isEmpty && $0.bookingReference == nil && $0.shareToken == nil })
    }

    @MainActor
    func testReplacementKeepsOldFileDocumentsAndLinkOnAbortOrFailedWrite() async throws {
        var old = sample()
        old.shareToken = "existing"
        let directory = try seed([old])
        let store = FlightStore(directory: directory)
        let doc = FlightDocs.folder(old.id).appending(path: "ticket.pdf")
        defer { FlightDocs.removeAll(for: old.id) }
        let content = Data("ticket".utf8)
        try content.write(to: doc)
        var replacement = sample("BA 6")
        replacement.arrival = FlightEndpoint(iata: "LHR", lat: 51.47, lon: -0.46)
        var missing = replacement
        missing.arrival = FlightEndpoint()
        XCTAssertNil(store.prepareImport([], replacing: true))
        XCTAssertNil(store.prepareImport([missing], replacing: true))
        let plan = try XCTUnwrap(store.prepareImport([replacement], replacing: true))
        XCTAssertEqual(plan.removedCount, 1)
        let cancelled = Task { @MainActor in store.commitImport(plan) }
        cancelled.cancel()
        let committed = await cancelled.value
        XCTAssertFalse(committed)
        let saved = directory.appendingPathExtension("saved")
        try FileManager.default.moveItem(at: directory, to: saved)
        XCTAssertFalse(store.commitImport(plan))
        XCTAssertFalse(store.delete([old.id]))
        XCTAssertFalse(store.rebook(replacement, replacing: old.id))
        XCTAssertFalse(store.suggest(replacement))
        XCTAssertTrue(store.pending.isEmpty)
        try FileManager.default.moveItem(at: saved, to: directory)
        XCTAssertEqual(store.flights, FlightStore(directory: directory).flights)
        XCTAssertEqual(store.flights.first?.shareToken, "existing")
        XCTAssertNil(DeviceSync.deleted[old.id.uuidString])
        XCTAssertEqual(try Data(contentsOf: doc), content)
    }

    @MainActor
    func testReimportReusesIdentityAndRejectsStalePlan() async throws {
        var old = sample()
        old.shareToken = "share"
        old.notes = "keep"
        let directory = try seed([old])
        let store = FlightStore(directory: directory)
        let replacement = sample()
        let plan = try XCTUnwrap(store.prepareImport([replacement], replacing: true))
        XCTAssertTrue(store.commitImport(plan))
        let restored = FlightStore(directory: directory)
        XCTAssertEqual(restored.flights.first?.id, old.id)
        XCTAssertEqual(restored.flights.first?.shareToken, old.shareToken)
        XCTAssertEqual(restored.flights.first?.notes, old.notes)
        let stale = try XCTUnwrap(store.prepareImport([sample("AF 12")], replacing: true))
        old.seat = "14A"
        XCTAssertTrue(store.update(old))
        XCTAssertFalse(store.commitImport(stale))
        XCTAssertEqual(FlightStore(directory: directory).flights.first?.seat, "14A")
    }

    @MainActor
    func testRemovingDuplicateKeepsPersonalDetailsAndDocument() async throws {
        var live = sample()
        live.lastUpdated = Date()
        var duplicate = sample()
        duplicate.bookingReference = "PRIVATE"
        duplicate.notes = "note"
        duplicate.seat = "4D"
        let directory = try seed([live, duplicate])
        let doc = FlightDocs.folder(duplicate.id).appending(path: "ticket.pdf")
        defer {
            FlightDocs.removeAll(for: live.id)
            FlightDocs.removeAll(for: duplicate.id)
            DeviceSync.deleted.removeValue(forKey: duplicate.id.uuidString)
        }
        try Data("ticket".utf8).write(to: doc)
        let store = FlightStore(directory: directory)
        XCTAssertEqual(store.removeDuplicates(), 1)
        let restored = FlightStore(directory: directory)
        XCTAssertEqual(restored.flights.first?.id, live.id)
        XCTAssertEqual(restored.flights.first?.bookingReference, duplicate.bookingReference)
        XCTAssertEqual(restored.flights.first?.notes, duplicate.notes)
        XCTAssertEqual(restored.flights.first?.seat, duplicate.seat)
        XCTAssertEqual(FlightDocs.list(live.id).first?.lastPathComponent, "ticket.pdf")
    }

    @MainActor
    func testBookingReferenceCannotBeAttachedToAnotherLeg() async {
        var candidate = FlightCandidate(number: "LX92", date: Date(), source: "mail", airports: ["ZRH", "GRU"])
        candidate.bookingReference = "PRIVATE"
        var other = sample()
        other.departure = other.arrival
        other.arrival = FlightEndpoint(iata: "EZE")
        XCTAssertNil(ImportView.match(candidate, in: [other]))
        let expected = sample()
        XCTAssertEqual(ImportView.match(candidate, in: [other, expected]), expected)
    }

    func testInboundMustLandAtOurAirportBeforeWeLeave() {
        let dep = Date(timeIntervalSince1970: 1_800_000_000)
        func leg(to: String?, landsAfter: TimeInterval) -> InboundFlight {
            InboundFlight(number: "LX 92", fromCode: "ZRH", fromCity: nil, status: nil, departure: nil, departed: true,
                          arrival: nil, scheduledArrival: dep.addingTimeInterval(landsAfter), landed: false, updated: dep, toCode: to)
        }
        XCTAssertTrue(leg(to: "GRU", landsAfter: -2 * 3600).brings(to: "GRU", before: dep))
        XCTAssertTrue(leg(to: nil, landsAfter: -2 * 3600).brings(to: "GRU", before: dep))
        XCTAssertFalse(leg(to: "GRU", landsAfter: 11 * 3600).brings(to: "GRU", before: dep))   // tomorrow's rotation
        XCTAssertFalse(leg(to: "EZE", landsAfter: -2 * 3600).brings(to: "GRU", before: dep))
    }

    func testImpossibleDatesAndCoordinatesAreRejected() {
        XCTAssertTrue(FlightTextParser.parse("LX92 2026-02-30 ZRH GRU", source: "test").isEmpty)
        XCTAssertFalse(FlightTextParser.parse("LX92 2028-02-29 ZRH GRU", source: "test").isEmpty)
        XCTAssertNil(FlightEndpoint(lat: 90.1, lon: 0).coordinate)
        XCTAssertNil(FlightEndpoint(lat: 0, lon: -181).coordinate)
        var flight = sample()
        flight.distanceKm = .infinity
        XCTAssertTrue(flight.computedDistanceKm?.isFinite == true)
        XCTAssertLessThanOrEqual(DocumentText.bounded(String(repeating: "😃", count: 30), 8).utf16.count, 8)
    }
}
