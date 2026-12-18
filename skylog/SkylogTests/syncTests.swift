import XCTest
@testable import Skylog

final class SyncTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_830_513_600)

    @MainActor
    func testUploadNeverCopiesPersonalChecksOrDoorCodes() throws {
        let personal = PackItem(name: "PrivateRx", done: true, note: "dosage", personal: true)
        let normal = PackItem(name: "umbrella")
        let trip = Trip(name: "Test", start: day, end: day, packing: [personal, normal], prep: [personal])
        let stay = TravelBooking(kind: .hotel, name: "Test", city: "", start: day, end: day, access: "SecretCode")
        let local = DeviceSync.Document(trips: [trip], bookings: [stay])
        let text = String(decoding: try JSONEncoder().encode(local.forUpload), as: UTF8.self)
        XCTAssertTrue(text.contains("umbrella"))
        for secret in ["PrivateRx", "dosage", "SecretCode", personal.id.uuidString] {
            XCTAssertFalse(text.contains(secret))
        }
        XCTAssertEqual(local.trips[0].packing, [personal, normal])
        XCTAssertEqual(local.bookings[0].access, "SecretCode")
        var sharing = local
        sharing.profile = DeviceSync.Profile(essentials: [.init(name: "PrivateRx", category: "health", perDay: true)])
        XCTAssertEqual(sharing.forUpload.profile?.essentials?.first?.name, "PrivateRx")
        XCTAssertEqual(sharing.forUpload.trips[0].packing, [normal])
    }

    func testNewerRemoteTripKeepsOnlyLocalPersonalItems() {
        let own = PackItem(name: "PrivateRx", done: true, note: "1/day", perDay: true, personal: true)
        let normal = PackItem(name: "umbrella", done: true)
        let local = Trip(name: "Local", start: day, end: day, packing: [own], prep: [own])
        var remote = local
        remote.name = "Edited"
        remote.packing = [normal, PackItem(name: "legacy", personal: true)]
        remote.prep = nil
        let result = remote.withLocalItems(from: local, essentials: [])
        XCTAssertEqual(result.name, "Edited")
        XCTAssertEqual(result.packing, [normal, own])
        XCTAssertEqual(result.prep, [own])
        XCTAssertEqual(result.withLocalItems(from: result, essentials: []), result)
        XCTAssertEqual(remote.withLocalItems(from: nil, essentials: []).packing, [normal])
        var removed = local
        removed.packing = []
        XCTAssertEqual(remote.withLocalItems(from: removed, essentials: [own]).packing, [normal])
    }

    @MainActor
    func testProfileRequiresConsentAndRevocationRemovesExistingCopy() {
        let local = DeviceSync.Profile(aboutMe: "local", modified: day)
        let server = DeviceSync.Profile(aboutMe: "other", modified: day.addingTimeInterval(-3600))
        XCTAssertNil(DeviceSync.profileForSync(local: local, remote: nil, share: false, removePending: false))
        XCTAssertEqual(DeviceSync.profileForSync(local: local, remote: server, share: true, removePending: false), local)
        XCTAssertNil(DeviceSync.profileForSync(local: local, remote: server, share: false, removePending: true))
        // An unconnected second installation cannot remove another device's intentional share.
        XCTAssertEqual(DeviceSync.profileForSync(local: local, remote: server, share: false, removePending: false), server)
    }

    @MainActor
    func testProfileChangesCannotRestartDeletedSyncEvenWhileRunning() {
        var queue = DeviceSync.SyncQueue()
        XCTAssertTrue(queue.begin(.automatic))
        XCTAssertFalse(queue.begin(.profileChanged))
        let retry = queue.finish()
        XCTAssertEqual(retry, .profileChanged)
        XCTAssertFalse(DeviceSync.Reason.profileChanged.canRestart)
        XCTAssertFalse(DeviceSync.Reason.automatic.canRestart)
        XCTAssertTrue(DeviceSync.Reason.enabled.canRestart)
        XCTAssertTrue(DeviceSync.Reason.manual.canRestart)
        XCTAssertTrue(queue.begin(.automatic))
        XCTAssertNil(queue.finish())
        XCTAssertTrue(queue.begin(.automatic))
        XCTAssertFalse(queue.begin(.manual))
        XCTAssertFalse(queue.begin(.profileChanged))
        XCTAssertFalse(queue.begin(.automatic))
        XCTAssertEqual(queue.finish(), .profileChanged)
    }

    func testOnlyOriginalUnmigratedCodeCanRemainInBookingFile() {
        var old = TravelBooking(kind: .hotel, name: "A", city: "", start: day, end: day, access: "original")
        let fresh = TravelBooking(kind: .hotel, name: "B", city: "", start: day, end: day, access: "new")
        let legacy = [old.id: "original"]
        XCTAssertEqual(old.forFile(legacy: legacy).access, "original")
        XCTAssertNil(fresh.forFile(legacy: legacy).access)
        old.access = "replacement"
        XCTAssertEqual(old.forFile(legacy: legacy).access, "original")
        XCTAssertNil(old.forFile(legacy: [:]).access)
        old.access = nil
        XCTAssertNil(old.forFile(legacy: legacy).access)
    }

    @MainActor
    func testFileWriteFailureDoesNotPublishChanges() {
        let missing = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let trips = TripStore(file: missing.appending(path: "trips.json"))
        let bookings = BookingStore(file: missing.appending(path: "bookings.json"))
        let trip = Trip(name: "Unsaved", start: day, end: day, packing: [])
        let stay = TravelBooking(kind: .hotel, name: "Unsaved", city: "", start: day, end: day)
        let failures = PersistenceFailure.count
        XCTAssertFalse(trips.replaceAll([trip]))
        XCTAssertFalse(bookings.upsert(stay))
        XCTAssertTrue(trips.trips.isEmpty)
        XCTAssertTrue(bookings.bookings.isEmpty)
        XCTAssertGreaterThanOrEqual(PersistenceFailure.count, failures + 2)
    }
    @MainActor
    func testServerSwitchInvalidatesDelayedSyncResponse() async throws {
        let url = try XCTUnwrap(URL(string: "https://one.invalid/data"))
        let original = DeviceSync.Destination(url: url, token: "first")
        var current: DeviceSync.Destination? = original
        try original.validate(current)
        await Task.yield()
        current = DeviceSync.Destination(url: try XCTUnwrap(URL(string: "https://two.invalid/data")), token: "first")
        XCTAssertThrowsError(try original.validate(current))
        XCTAssertThrowsError(try original.validate(DeviceSync.Destination(url: url, token: "second")))
        XCTAssertThrowsError(try original.validate(nil))
    }

    func testConflictingStaysCannotEraseAnExtensionOrADoorCode() {
        let original = TravelBooking(kind: .hotel, name: "Inn", city: "Bern", start: day,
                                     end: day.addingTimeInterval(2 * 86400), bookingReference: "REF123",
                                     modified: day, access: "PIN")
        var extended = original
        extended.id = UUID()
        extended.modified = day.addingTimeInterval(100)
        extended.end = day.addingTimeInterval(5 * 86400)
        extended.access = nil
        XCTAssertTrue(original.isSame(as: extended))
        XCTAssertFalse(original.canFoldDuplicate(extended))
        XCTAssertFalse(extended.canFoldDuplicate(original))
        extended.end = original.end
        XCTAssertTrue(original.canFoldDuplicate(extended))
    }
}
