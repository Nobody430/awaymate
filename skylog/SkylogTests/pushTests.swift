import XCTest
@testable import Skylog

final class PushTests: XCTestCase {
    private let token = "123456789abcdefghijklm"

    func testRevocationIsQueuedEvenWhenCleanupFails() {
        var queued: [String] = []
        var result = ShareRevocation()
        result.end(token, queue: { queued.append($0) }) { false }
        result.end("second", queue: { queued.append($0) }) { true }
        XCTAssertEqual(queued, [token, "second"])
        XCTAssertEqual(result.count, 2)
        XCTAssertFalse(result.savedLocally)
    }

    func testConfirmationRequiresSuccessAndCorrectPage() throws {
        let body = Data("""
        {"ok":true,"published":{"trips":[{"token":"\(token)","count":60}],"flights":["abcdefghij1234567890"]}}
        """.utf8)
        let confirmed = try XCTUnwrap(ShareReceipt.parse(status: 200, data: body))
        XCTAssertTrue(confirmed.includesTrip(token, count: 60))
        XCTAssertFalse(confirmed.includesTrip(token, count: 59))
        XCTAssertFalse(confirmed.includesTrip("abcdefghij1234567890", count: 60))
        XCTAssertFalse(confirmed.flights.contains(token))
        XCTAssertTrue(confirmed.flights.contains("abcdefghij1234567890"))
        XCTAssertNil(ShareReceipt.parse(status: 401, data: body))
        XCTAssertNil(ShareReceipt.parse(status: 200, data: Data(#"{"ok":true}"#.utf8)))
        XCTAssertNil(ShareReceipt.parse(status: 200, data: Data(#"{"ok":false,"published":{"flights":[],"trips":[]}}"#.utf8)))
    }

    func testOfflineAttemptClearsConfirmationAndServerSwitchCannotReuseIt() {
        let body = Data("""
        {"ok":true,"published":{"trips":[{"token":"\(token)","count":1}],"flights":[]}}
        """.utf8)
        let shares = ShareConfirmation()
        shares.receive(source: "own|example.org", status: 200, data: body)
        XCTAssertNotNil(shares.receipt(for: "own|example.org"))
        XCTAssertNil(shares.receipt(for: "guest|example.org"))
        XCTAssertNil(shares.receipt(for: "own|other.example"))
        shares.receive(source: "own|example.org", status: 0, data: Data())
        XCTAssertNil(shares.receipt(for: "own|example.org"))
    }

    func testSixthTripCannotDisplaceAnotherLink() {
        let day = TripDay.today
        let start = TripDay.stored(day)
        var trips = (0..<6).map { n in
            Trip(name: "Trip \(n)", start: start, end: start, packing: [], shareToken: UUID().uuidString)
        }
        let sixth = trips.removeLast()
        XCTAssertFalse(TripPublication.hasRoom(for: sixth, in: trips))
        XCTAssertTrue(TripPublication.hasRoom(for: trips[0], in: trips))
        XCTAssertFalse(TripPublication.hasRoom(for: sixth, in: trips + [sixth]))
        XCTAssertEqual(TripPublication.selected(trips + [sixth]).map(\.id), trips.map(\.id))
        trips[0].shareToken = nil
        XCTAssertTrue(TripPublication.hasRoom(for: sixth, in: trips))
    }

    @MainActor
    func testSixtyFirstStopAndPrivateFieldsAreExcluded() async throws {
        let bookings = (0..<61).map { i in
            let day = Date(timeIntervalSince1970: Double(i) * 86400)
            return TravelBooking(kind: .hotel, name: "Stop \(i)", city: "City", address: "PRIVATE_ADDRESS",
                                 start: day, end: day, bookingReference: "PRIVATE_CODE", access: "PRIVATE_PIN", note: "PRIVATE_NOTE")
        }
        var cancelled = bookings[0]
        cancelled.cancelled = true
        let page = PushClient.tripItems(flights: [], bookings: bookings + [cancelled])
        XCTAssertEqual(page.total, 61)
        XCTAssertEqual(page.items.count, 60)
        XCTAssertEqual(page.omitted.map(\.id), [bookings[60].id])
        XCTAssertEqual(page.items.last?["name"] as? String, "Stop 59")
        let data = try JSONSerialization.data(withJSONObject: page.items)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("PRIVATE_"))
    }

    @MainActor
    func testUndatedFlightIsListedWithoutTakingUpASlot() async {
        let undated = Flight(number: "LX 10", date: "1970-01-01", departure: FlightEndpoint(), arrival: FlightEndpoint())
        let day = Date(timeIntervalSince1970: 86400)
        let stay = TravelBooking(kind: .hotel, name: "Hotel", city: "City", start: day, end: day)
        let page = PushClient.tripItems(flights: [undated], bookings: [stay])
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.omitted.map(\.id), [undated.id])
    }

    func testInvitationOnlyAcceptsTheInviteRoute() {
        let valid = "awaymate://invite?s=server.example&c=abcdefghijkl"
        XCTAssertEqual(Invite.parse(valid)?.server, "server.example")
        XCTAssertNil(Invite.parse("awaymate://other?s=server.example&c=abcdefghijkl"))
        XCTAssertNil(Invite.parse("awaymate://invite?s=other.example&s=server.example&c=abcdefghijkl"))
        XCTAssertNil(Invite.parse("awaymate://invite?s=server.example:invalid&c=abcdefghijkl"))
    }

    func testWebLinksCannotDisguiseTheirDestination() throws {
        let url = try XCTUnwrap(URL(string: "https://trusted.example@elsewhere.example/"))
        XCTAssertFalse(Safe.web(url))
        XCTAssertNil(TripAssistant.chatgpt.chat("https://elsewhere.example@chatgpt.com/chat"))
        XCTAssertNotNil(TripAssistant.chatgpt.chat("https://chatgpt.com/chat"))
    }

    func testStoredDaysBefore1970AndInvalidCountdown() {
        XCTAssertTrue(TripDay.isDay(TripDay.stored(-2)))
        XCTAssertEqual(TripDay.index(TripDay.stored(-2)), -2)
        XCTAssertEqual(Fmt.countdown(.infinity), "0m")
    }

    @MainActor
    func testStalePositionCannotLandAFlightOrOverwriteNewerFix() async {
        let now = Date()
        var flight = Flight(number: "LX 10", date: "2026-07-06", status: "EnRoute",
                            departure: FlightEndpoint(lat: 47, lon: 8, scheduled: now.addingTimeInterval(-3600)),
                            arrival: FlightEndpoint(lat: 48, lon: 9, scheduled: now))
        let old = LivePosition(lat: 48, lon: 9, onGround: true, timestamp: now.addingTimeInterval(-3600), source: "test")
        XCTAssertTrue(LiveADSB.apply(.init(position: old, onGround: true), to: &flight, now: now).isEmpty)
        XCTAssertNil(flight.lastPosition)
        var current = old
        current.timestamp = now
        current.onGround = false
        flight.lastPosition = current
        var late = old
        late.timestamp = now.addingTimeInterval(-1)
        XCTAssertTrue(LiveADSB.apply(.init(position: late, onGround: true), to: &flight, now: now).isEmpty)
        XCTAssertEqual(flight.lastPosition, current)
    }

    @MainActor
    func testFamilyMessageCannotIntroduceOtherQueryArguments() async throws {
        let message = "Gates A & B&phone=123"
        let link = try XCTUnwrap(FamilyShare.whatsAppLink(message))
        let query = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(query, [URLQueryItem(name: "text", value: message)])
    }

    func testWidgetReadsLegacyDataAndUsesAirportTime() throws {
        let legacy = Data("""
        {"id":"X","number":"LX 10","from":"ZRH","to":"LIS","fromCity":"Zurich","toCity":"Lisbon",
         "departure":0,"arrival":3600,"status":"scheduled","delayMinutes":0}
        """.utf8)
        var flight = try JSONDecoder().decode(WidgetFlight.self, from: legacy)
        XCTAssertNil(flight.fromTZ)
        flight.fromTZ = "Pacific/Honolulu"
        XCTAssertEqual(flight.departureTime, airportTime(flight.departure, "Pacific/Honolulu"))
    }

    @MainActor
    func testEditingTheServerNeverCombinesANewAddressWithThePreviousCredential() {
        var saved = PushServerDraft(address: "first.invalid", token: "old")
        var draft = saved
        draft.address = "https://second.invalid"
        draft.token = "new"
        XCTAssertEqual(saved.address, "first.invalid")
        XCTAssertFalse(draft.commit(writeToken: { _ in false }, writeAddress: { saved.address = $0 }))
        XCTAssertEqual(saved.address, "first.invalid")
        XCTAssertTrue(draft.commit(writeToken: { saved.token = $0; return true }, writeAddress: {
            XCTAssertEqual(saved.token, "new")
            saved.address = $0
        }))
        XCTAssertEqual(saved, draft)
        draft.address = "https://label@wrong.invalid"
        XCTAssertFalse(draft.isValid)
        draft.address = "ftp://wrong.invalid"
        XCTAssertFalse(draft.isValid)
        draft.address = "https://wrong.invalid?query"
        XCTAssertFalse(draft.isValid)
    }

    func testOfflineRevocationSurvivesSuccessfulSyncOnAnotherServerOrRole() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["legacy"], forKey: "revokedSharesPending")
        let first = RevocationQueue(server: "https://one.invalid/", guest: nil, defaults: defaults)
        let second = RevocationQueue(server: "https://two.invalid/", guest: nil, defaults: defaults)
        let guest = RevocationQueue(server: "https://one.invalid/", guest: "guest-secret", defaults: defaults)
        first.adoptLegacy()
        first.add([token])
        second.adoptLegacy()
        XCTAssertTrue(second.pending.isEmpty)
        XCTAssertTrue(guest.pending.isEmpty)
        second.add(["other"])
        second.confirm(second.pending)
        let resumed = RevocationQueue(server: "https://one.invalid/", guest: nil, defaults: defaults)
        XCTAssertEqual(resumed.pending, ["legacy", token])
        guest.add(["guest-link"])
        XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.contains("guest-secret") })
        resumed.move(to: second)
        XCTAssertTrue(first.pending.isEmpty)
        XCTAssertEqual(second.pending, ["legacy", token])
        XCTAssertEqual(guest.pending, ["guest-link"])
    }
}
