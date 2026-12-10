// Tests for ScaleStore, on an in-memory container.
import Foundation
import ScaleInstrument
import SwiftData
import Testing
@testable import ScaleStore

// MARK: Fixtures

let stamp = SessionStamp(participantCode: "P07", deviceName: "iPad", deviceCustomId: "iPad-Labo-2")
let t0 = Date(timeIntervalSince1970: 1_800_000_000)

let rendering = RenderingConditions(
    colorScheme: .light, deviceModel: "iPad16,3", windowWidthPt: 1032, windowHeightPt: 1376,
    pointsPerUnit: 60, increaseContrast: false, reduceTransparency: false,
    dynamicTypeSize: .large, boldText: false, invertColors: false)

func context(for response: Response, start: Response? = nil) -> MeasurementContext {
    MeasurementContext(
        style: .classic, feedback: .classicPreset, language: "fr",
        startResponse: start ?? ModalityConfig.of(response.modality).defaultStart,
        resetBehavior: .defaultStart, durationMs: 4_250, rendering: rendering, appVersion: "2.0.0")
}

let basic = Response.basicIOS(DistanceResponse(d: 1))

@MainActor
func makeStore() throws -> SessionStore {
    let container = try StoreFactory.makeContainer(sync: .off, inMemory: true)
    return SessionStore(container: container)
}

@MainActor
func count<T: PersistentModel>(_ type: T.Type, in store: SessionStore) throws -> Int {
    try store.context.fetchCount(FetchDescriptor<T>())
}

// MARK: Recording

@MainActor
@Suite("Recording")
struct RecordingTests {
    @Test("A new container holds no session")
    func emptyAtStart() throws {
        let store = try makeStore()
        #expect(try count(SessionModel.self, in: store) == 0)
        #expect(try count(MeasurementModel.self, in: store) == 0)
    }

    @Test("The first save creates the session, stamped; later saves reuse it")
    func lazySession() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        #expect(try count(SessionModel.self, in: store) == 1)
        #expect(session.createdAt == t0)
        #expect(session.participantCode == "P07")
        #expect(session.deviceName == "iPad")
        #expect(session.deviceCustomId == "iPad-Labo-2")

        let other = SessionStamp(participantCode: "P99", deviceName: "x", deviceCustomId: nil)
        let again = try store.record(
            basic, context: context(for: basic), at: t0.addingTimeInterval(5), in: session.id, stamp: other)
        #expect(again === session)
        #expect(try count(SessionModel.self, in: store) == 1)
        #expect(try count(MeasurementModel.self, in: store) == 2)
        #expect(session.participantCode == "P07", "the stamp is fixed at creation")
    }

    @Test(
        "A non-finite rendering value is refused, and nothing is written",
        arguments: [Double.nan, .infinity, -.infinity])
    func nonFiniteRendering(_ bad: Double) throws {
        let store = try makeStore()
        var ctx = context(for: basic)
        ctx.windowWidthPt = bad
        #expect {
            try store.record(basic, context: ctx, at: t0, in: nil, stamp: stamp)
        } throws: { error in
            if case .encodingFailed = error as? StoreError { true } else { false }
        }
        #expect(try count(MeasurementModel.self, in: store) == 0)
        #expect(try count(SessionModel.self, in: store) == 0)
    }

    @Test("Every record ends with a real save")
    func savesEachTime() throws {
        let store = try makeStore()
        try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        #expect(store.context.hasChanges == false)
    }

    @Test("An out-of-domain response throws and leaves the store empty")
    func invalidResponseWritesNothing() throws {
        let store = try makeStore()
        let bad = Response.basicIOS(DistanceResponse(d: 4.5))
        #expect(throws: StoreError.invalidResponse(.outOfDomain(field: "d", value: 4.5, lower: 0, upper: 4))) {
            try store.record(bad, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        }
        #expect(try count(SessionModel.self, in: store) == 0)
        #expect(try count(MeasurementModel.self, in: store) == 0)
    }

    @Test("A start configuration from another modality throws")
    func startFromOtherModality() throws {
        let store = try makeStore()
        let start = Response.overlap(DistanceResponse(d: 1))
        #expect(throws: StoreError.invalidResponse(.modalityMismatch(expected: .basicIOS, found: .overlap))) {
            try store.record(basic, context: context(for: basic, start: start), at: t0, in: nil, stamp: stamp)
        }
        #expect(try count(SessionModel.self, in: store) == 0)
    }

    @Test("The stored geometry, position and context read back unchanged", arguments: ModalityID.allCases)
    func roundTrip(modality: ModalityID) throws {
        let store = try makeStore()
        let config = ModalityConfig.of(modality)
        var generator = SplitMix(seed: 42)
        let response = config.randomStart(using: &generator)
        let ctx = context(for: response)
        let session = try store.record(response, context: ctx, at: t0, in: nil, stamp: stamp)
        let stored = try #require(session.orderedMeasurements.first)
        #expect(stored.modality == modality)
        #expect(stored.position == (try config.position(of: response)))
        #expect(try stored.response() == response)
        #expect(try stored.context() == ctx)
        #expect(stored.schemaVersion == InstrumentVersions.schema)
        #expect(stored.instrumentVersion == InstrumentVersions.instrument)
        if config.isCategorical { #expect(stored.position == nil) }
    }

    @Test("A corrupt payload is a loud error, not a default value")
    func corruptPayload() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let stored = try #require(session.orderedMeasurements.first)
        stored.payloadData = Data("{\"modality\":\"basic_ios\"}".utf8)
        #expect(throws: StoreError.self) { try stored.response() }
    }

    @Test("A stored response out of its domain is reported as corrupt on read")
    func outOfDomainOnRead() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let stored = try #require(session.orderedMeasurements.first)
        var payload = try #require(JSONSerialization.jsonObject(with: stored.payloadData) as? [String: Any])
        #expect(payload["d"] != nil)
        payload["d"] = 9.0
        stored.payloadData = try JSONSerialization.data(withJSONObject: payload)
        #expect {
            try stored.response()
        } throws: { error in
            guard case StoreError.corruptRecord(field: "payloadData", _) = error else { return false }
            return true
        }
    }

    @Test("A modality column that disagrees with the payload is reported as corrupt")
    func modalityMismatchOnRead() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let stored = try #require(session.orderedMeasurements.first)
        stored.modalityRaw = ModalityID.overlap.rawValue
        #expect {
            try stored.response()
        } throws: { error in
            guard case StoreError.corruptRecord(field: "modalityRaw", _) = error else { return false }
            return true
        }
    }

    @Test("A stored position that disagrees with the geometry fails the verified read")
    func positionMismatchOnRead() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let stored = try #require(session.orderedMeasurements.first)
        _ = try stored.verifiedResponse()
        stored.position = (stored.position ?? 0) + 0.01
        #expect {
            try stored.verifiedResponse()
        } throws: { error in
            guard case StoreError.corruptRecord(field: "position", _) = error else { return false }
            return true
        }
    }
}

// MARK: Ordering

@MainActor
@Suite("Ordering")
struct OrderingTests {
    @Test("Measurements come back sorted by timestamp, whatever the insertion order")
    func measurementsByTimestamp() throws {
        let store = try makeStore()
        let offsets: [TimeInterval] = [30, 10, 50, 20, 40]
        var session: SessionModel?
        for offset in offsets {
            session = try store.record(
                basic, context: context(for: basic), at: t0.addingTimeInterval(offset), in: session?.id, stamp: stamp)
        }
        let times = try #require(session).orderedMeasurements.map { $0.timestamp.timeIntervalSince(t0) }
        #expect(times == [10, 20, 30, 40, 50])
    }

    @Test("Equal timestamps are ordered by identifier, deterministically")
    func tieBreak() throws {
        let store = try makeStore()
        var session: SessionModel?
        for _ in 0..<6 {
            session = try store.record(basic, context: context(for: basic), at: t0, in: session?.id, stamp: stamp)
        }
        let ids = try #require(session).orderedMeasurements.map(\.id.uuidString)
        #expect(ids == ids.sorted())
    }

    @Test("Sessions come back sorted by creation date")
    func sessionsByCreation() throws {
        let store = try makeStore()
        for offset: TimeInterval in [300, 100, 200] {
            try store.record(basic, context: context(for: basic), at: t0.addingTimeInterval(offset), in: nil, stamp: stamp)
        }
        let created = try store.activeSessions().map { $0.createdAt.timeIntervalSince(t0) }
        #expect(created == [100, 200, 300])
    }

    @Test("Sessions created at the same instant are ordered by identifier")
    func sessionTieBreak() throws {
        let store = try makeStore()
        for _ in 0..<6 {
            try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        }
        let ids = try store.activeSessions().map(\.id.uuidString)
        #expect(ids == ids.sorted())
    }
}

// MARK: Saving into a session that changed

@MainActor
@Suite("Saving into a session that changed")
struct StaleSessionTests {
    func save(_ store: SessionStore, into id: UUID?) throws(StoreError) {
        try store.record(basic, context: context(for: basic), at: t0, in: id, stamp: stamp)
    }

    @Test("A permanently deleted session is reported, and nothing is written")
    func deletedSession() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let id = session.id
        try store.deletePermanently(session)
        #expect(throws: StoreError.sessionNotFound(id)) { try save(store, into: id) }
        #expect(try count(MeasurementModel.self, in: store) == 0)
        #expect(try count(SessionModel.self, in: store) == 0)
        #expect(store.context.hasChanges == false)
    }

    @Test("After clearing the store, the old session is reported, and nothing is written")
    func clearedSession() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        try store.clearLocalData()
        // A batch delete would leave this loaded object attached to its
        // context and still listing its measurement; a per-object delete
        // detaches it once saved.
        #expect(session.modelContext == nil, "a loaded object is detached, not left as a ghost")
        #expect(throws: StoreError.sessionNotFound(session.id)) { try save(store, into: session.id) }
        #expect(try count(MeasurementModel.self, in: store) == 0)
    }

    @Test("A session from an earlier container is reported, not related across stores")
    func sessionFromAnotherContainer() throws {
        let first = try makeStore()
        let foreign = try first.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let second = try makeStore()
        #expect(throws: StoreError.sessionNotFound(foreign.id)) { try save(second, into: foreign.id) }
        #expect(try count(MeasurementModel.self, in: second) == 0)
        #expect(try count(MeasurementModel.self, in: first) == 1)
    }

    @Test("A trashed session refuses new measurements")
    func trashedSession() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        try store.moveToTrash(session, at: t0)
        #expect(throws: StoreError.sessionInTrash(session.id)) { try save(store, into: session.id) }
        #expect(try count(MeasurementModel.self, in: store) == 1)
    }

    @Test("A session is found by its identifier, trashed or not")
    func lookup() throws {
        let store = try makeStore()
        let session = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        #expect(try store.session(withID: session.id) === session)
        try store.moveToTrash(session, at: t0)
        #expect(try store.session(withID: session.id) === session)
        #expect(try store.session(withID: UUID()) == nil)
    }
}

// MARK: Trash

@MainActor
@Suite("Trash")
struct TrashTests {
    /// Three sessions of two measurements each, created at t0, t0+1, t0+2.
    func threeSessions(_ store: SessionStore) throws -> [SessionModel] {
        try (0..<3).map { i in
            let at = t0.addingTimeInterval(TimeInterval(i))
            let s = try store.record(basic, context: context(for: basic), at: at, in: nil, stamp: stamp)
            try store.record(basic, context: context(for: basic), at: at.addingTimeInterval(0.5), in: s.id, stamp: stamp)
            return s
        }
    }

    @Test("A trashed session leaves the active list and joins the trash")
    func trashExcluded() throws {
        let store = try makeStore()
        let sessions = try threeSessions(store)
        try store.moveToTrash(sessions[1], at: t0.addingTimeInterval(60))
        #expect(try store.activeSessions().map(\.id) == [sessions[0].id, sessions[2].id])
        #expect(try store.trashedSessions().map(\.id) == [sessions[1].id])
        #expect(sessions[1].isInTrash)
        #expect(try count(MeasurementModel.self, in: store) == 6, "soft delete keeps the data")
    }

    @Test("A restored session returns to the active list")
    func restore() throws {
        let store = try makeStore()
        let sessions = try threeSessions(store)
        try store.moveToTrash(sessions[0], at: t0)
        try store.restore(sessions[0])
        #expect(try store.activeSessions().count == 3)
        #expect(try store.trashedSessions().isEmpty)
        #expect(sessions[0].deletedAt == nil)
    }

    @Test("Permanent deletion removes the session and its measurements")
    func deletePermanently() throws {
        let store = try makeStore()
        let sessions = try threeSessions(store)
        try store.deletePermanently(sessions[2])
        #expect(try count(SessionModel.self, in: store) == 2)
        #expect(try count(MeasurementModel.self, in: store) == 4)
    }

    @Test("Emptying the trash deletes only trashed sessions")
    func emptyTrash() throws {
        let store = try makeStore()
        let sessions = try threeSessions(store)
        try store.moveToTrash(sessions[0], at: t0)
        try store.moveToTrash(sessions[2], at: t0)
        try store.emptyTrash()
        #expect(try store.activeSessions().map(\.id) == [sessions[1].id])
        #expect(try store.trashedSessions().isEmpty)
        #expect(try count(MeasurementModel.self, in: store) == 2)
    }
}

// MARK: Clear all data and container

@MainActor
@Suite("Clear all data and container")
struct ClearAndContainerTests {
    @Test("Clearing removes every session and measurement, trashed and orphaned included")
    func clearEverything() throws {
        let store = try makeStore()
        let a = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let b = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        try store.moveToTrash(b, at: t0)
        // A measurement that lost its session, as a sync merge could leave.
        let orphan = try MeasurementModel.make(response: basic, context: context(for: basic), at: t0)
        store.context.insert(orphan)
        try store.context.save()
        _ = a

        try store.clearLocalData()
        #expect(try count(SessionModel.self, in: store) == 0)
        #expect(try count(MeasurementModel.self, in: store) == 0)
        #expect(store.context.hasChanges == false)
    }

    @Test("Clear all data wipes the local store first, then erases iCloud")
    func clearAllDataOrder() async throws {
        let store = try makeStore()
        _ = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let eraser = CloudEraserDouble(probe: { try? count(SessionModel.self, in: store) })
        try await store.clearAllData(cloud: eraser)
        #expect(await eraser.calls == 1)
        #expect(await eraser.sessionsAtErase == 0)
        #expect(try count(MeasurementModel.self, in: store) == 0)
    }

    @Test("When iCloud cannot be erased, the local data is gone and the error says so")
    func clearAllDataCloudFailure() async throws {
        let store = try makeStore()
        _ = try store.record(basic, context: context(for: basic), at: t0, in: nil, stamp: stamp)
        let eraser = CloudEraserDouble(failure: CloudDown())
        await #expect(throws: ClearAllDataError.cloudFailed(String(describing: CloudDown()))) {
            try await store.clearAllData(cloud: eraser)
        }
        #expect(await eraser.calls == 1)
        #expect(try count(SessionModel.self, in: store) == 0)
    }

    @Test("Sync is off until an explicit choice")
    func syncDefaultsOff() {
        #expect(SyncMode.defaultMode == .off)
    }

    @Test("Only the iCloud mode on disk enables CloudKit mirroring")
    func cloudKitSetting() {
        // The comparison goes through descriptions; guard against two
        // settings that would describe themselves identically.
        #expect(String(describing: ModelConfiguration.CloudKitDatabase.none)
            != String(describing: ModelConfiguration.CloudKitDatabase.automatic))
        #expect(String(describing: StoreFactory.configuration(sync: .off).cloudKitDatabase)
            == String(describing: ModelConfiguration.CloudKitDatabase.none))
        #expect(String(describing: StoreFactory.configuration(sync: .iCloud, inMemory: true).cloudKitDatabase)
            == String(describing: ModelConfiguration.CloudKitDatabase.none))
        let pinned = ModelConfiguration.CloudKitDatabase.private(StoreFactory.cloudKitContainerIdentifier)
        #expect(String(describing: pinned) != String(describing: ModelConfiguration.CloudKitDatabase.automatic))
        #expect(String(describing: StoreFactory.configuration(sync: .iCloud).cloudKitDatabase)
            == String(describing: pinned))
    }

    @Test("The store mirrors to the container declared in the app's entitlements")
    func containerMatchesEntitlements() throws {
        let entitlements = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "IoS Scale/IoS Scale.entitlements")
        let plist = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: entitlements), format: nil) as? [String: Any])
        let containers = try #require(plist["com.apple.developer.icloud-container-identifiers"] as? [String])
        #expect(containers.contains(StoreFactory.cloudKitContainerIdentifier))
    }

    @Test("The v2 store has its own name, apart from the v1 store")
    func storeName() {
        #expect(StoreFactory.configuration(sync: .off).name == "IOSScale-v2")
    }
}

// MARK: Support

/// Deterministic generator (SplitMix64) for reproducible random starts.
struct CloudDown: Error, Sendable {}

/// Records calls to the iCloud erase and, through `probe`, what the local
/// store held at that moment.
actor CloudEraserDouble: CloudRecordEraser {
    private(set) var calls = 0
    private(set) var sessionsAtErase: Int?
    let failure: CloudDown?
    let probe: (@MainActor @Sendable () -> Int?)?

    init(failure: CloudDown? = nil, probe: (@MainActor @Sendable () -> Int?)? = nil) {
        self.failure = failure
        self.probe = probe
    }

    func eraseAllRecords() async throws {
        calls += 1
        if let probe { sessionsAtErase = await probe() }
        if let failure { throw failure }
    }
}

struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
