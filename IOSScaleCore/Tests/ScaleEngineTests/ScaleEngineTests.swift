// Tests for ScaleEngine: the save, reset and exit state machine.
import Foundation
import ScaleInstrument
import ScaleStore
import SwiftData
import Testing
@testable import ScaleEngine

// MARK: Doubles

final class FakeTimer: MonotonicTimer {
    var now: Duration = .zero
    func elapsed() -> Duration { now }
    func advance(_ d: Duration) { now += d }
}

@MainActor
final class StubRendering: RenderingConditionsProvider {
    var conditions = RenderingConditions(
        colorScheme: .light, deviceModel: "iPad16,3", windowWidthPt: 1032, windowHeightPt: 1376,
        pointsPerUnit: 60, increaseContrast: false, reduceTransparency: false,
        dynamicTypeSize: .large, boldText: false, invertColors: false)
    func currentConditions() -> RenderingConditions { conditions }
}

/// Delegates to a real store, but fails while `failing` is true.
@MainActor
final class FlakyRecorder: MeasurementRecorder {
    let store: SessionStore
    var failing = false
    init(store: SessionStore) { self.store = store }
    func record(
        _ response: Response, context: MeasurementContext, at timestamp: Date,
        in sessionID: UUID?, stamp: SessionStamp
    ) throws(StoreError) -> SessionModel {
        if failing { throw .saveFailed("disk full") }
        return try store.record(response, context: context, at: timestamp, in: sessionID, stamp: stamp)
    }
}

struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: Fixture

let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@MainActor
final class Fixture {
    let store: SessionStore
    let recorder: FlakyRecorder
    let timer = FakeTimer()
    let rendering = StubRendering()
    var events: [CelebrationEvent] = []
    let engine: MeasurementSession

    init(
        _ modality: ModalityID = .basicIOS, rule: ResetBehavior = .defaultStart,
        celebrations: Bool = true, seed: UInt64 = 7
    ) throws {
        store = SessionStore(container: try StoreFactory.makeContainer(sync: .off, inMemory: true))
        recorder = FlakyRecorder(store: store)
        let settings = SessionSettings(
            style: .classic,
            feedback: FeedbackOptions(showsValue: false, showsLabels: false, celebrations: celebrations),
            language: "fr", resetBehavior: rule, appVersion: "2.0.0",
            stamp: SessionStamp(participantCode: "P07", deviceName: "iPad", deviceCustomId: nil))
        let clock = clock
        engine = MeasurementSession(
            modality: modality, settings: settings, recorder: recorder, rendering: rendering,
            timer: timer, now: { clock.date }, generator: SplitMix(state: seed))
        engine.onCelebration = { [unowned self] in self.events.append($0) }
    }

    /// Wall clock for timestamps, settable from tests.
    final class WallClock { var date = t0 }
    let clock = WallClock()
    func setDate(_ d: Date) { clock.date = d }

    func measurements() throws -> [MeasurementModel] {
        try store.context.fetch(FetchDescriptor<MeasurementModel>()).sorted { $0.timestamp < $1.timestamp }
    }

    func sessionCount() throws -> Int {
        try store.context.fetchCount(FetchDescriptor<SessionModel>())
    }
}

func basic(_ d: Double) -> Response { .basicIOS(DistanceResponse(d: d)) }

// MARK: State machine

@MainActor
@Suite("Save and reset")
struct SaveResetTests {
    @Test("A new engine shows the default start and has nothing to save")
    func initialState() throws {
        let f = try Fixture()
        #expect(f.engine.response == basic(2))
        #expect(f.engine.startResponse == basic(2))
        #expect(f.engine.appliedStartRule == .defaultStart)
        #expect(f.engine.hasUnsavedChanges == false)
        #expect(f.engine.sessionID == nil)
        #expect(try f.sessionCount() == 0)
    }

    @Test("Moving creates unsaved changes; moving back to the start clears them")
    func unsavedChanges() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(3))
        #expect(f.engine.hasUnsavedChanges)
        try f.engine.update(to: basic(2))
        #expect(f.engine.hasUnsavedChanges == false)
        try f.engine.setPosition(0.9)
        #expect(f.engine.hasUnsavedChanges)
    }

    @Test("An invalid configuration throws and changes nothing")
    func invalidUpdate() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(3))
        #expect(throws: EngineError.invalid(.outOfDomain(field: "d", value: -0.1, lower: 0, upper: 4))) {
            try f.engine.update(to: basic(-0.1))
        }
        #expect(throws: EngineError.invalid(.modalityMismatch(expected: .basicIOS, found: .overlap))) {
            try f.engine.update(to: .overlap(DistanceResponse(d: 1)))
        }
        #expect(f.engine.response == basic(3))
    }

    @Test("Reset returns to the trial's start and clears unsaved changes")
    func resetToStart() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(0.5))
        try f.engine.reset()
        #expect(f.engine.response == basic(2))
        #expect(f.engine.hasUnsavedChanges == false)
    }

    @Test("A save stores one measurement, creates the session, and starts the next trial")
    func saveStartsNextTrial() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        try f.engine.save()
        let stored = try f.measurements()
        #expect(stored.count == 1)
        #expect(try stored[0].response() == basic(1))
        #expect(try f.sessionCount() == 1)
        #expect(f.engine.sessionID != nil)
        #expect(f.engine.savedCount == 1)
        #expect(f.engine.response == basic(2), "default start for the next trial")
        #expect(f.engine.hasUnsavedChanges == false)
    }

    @Test("The start configuration can itself be saved as the answer")
    func saveWithoutMoving() throws {
        let f = try Fixture()
        try f.engine.save()
        #expect(try f.measurements().count == 1)
    }

    @Test("Successive saves land in one session")
    func oneSession() throws {
        let f = try Fixture()
        for d in [1.0, 3.0, 0.0] {
            try f.engine.update(to: basic(d))
            try f.engine.save()
        }
        #expect(try f.sessionCount() == 1)
        #expect(try f.measurements().count == 3)
    }

    @Test("The timestamp comes from the injected clock")
    func timestamp() throws {
        let f = try Fixture()
        let later = t0.addingTimeInterval(90)
        f.setDate(later)
        try f.engine.save()
        #expect(try f.measurements()[0].timestamp == later)
        let id = try #require(f.engine.sessionID)
        #expect(try f.store.session(withID: id)?.createdAt == later)
    }
}

@MainActor
@Suite("Exit flow")
struct ExitTests {
    @Test("With unsaved changes, exit offers save, discard or cancel")
    func unsavedSheet() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        try f.engine.requestExit()
        #expect(f.engine.exitSheet == .unsavedChanges)
        #expect(f.engine.exitSheet?.choices == [.saveAndExit, .discardAndExit, .cancel])
    }

    @Test("Without unsaved changes, exit offers end session or cancel")
    func confirmSheet() throws {
        let f = try Fixture()
        try f.engine.requestExit()
        #expect(f.engine.exitSheet == .confirmEnd)
        #expect(f.engine.exitSheet?.choices == [.endSession, .cancel])
    }

    @Test("Cancel closes the sheet and leaves the session as it was", arguments: [true, false])
    func cancel(moved: Bool) throws {
        let f = try Fixture()
        if moved { try f.engine.update(to: basic(1)) }
        try f.engine.requestExit()
        try f.engine.choose(.cancel)
        #expect(f.engine.exitSheet == nil)
        #expect(f.engine.isEnded == false)
        #expect(f.engine.hasUnsavedChanges == moved)
        #expect(f.engine.response == (moved ? basic(1) : basic(2)))
    }

    @Test("Save and exit stores the pending measurement once, then ends")
    func saveAndExit() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        try f.engine.requestExit()
        try f.engine.choose(.saveAndExit)
        #expect(try f.measurements().count == 1)
        #expect(f.engine.isEnded)
        #expect(f.engine.exitSheet == nil)
    }

    @Test("Discard and exit stores nothing; an untouched session leaves no row")
    func discardAndExit() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        try f.engine.requestExit()
        try f.engine.choose(.discardAndExit)
        #expect(f.engine.isEnded)
        #expect(try f.sessionCount() == 0)
        #expect(try f.measurements().isEmpty)
    }

    @Test("Saving then ending does not store a duplicate")
    func noDuplicate() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        try f.engine.save()
        try f.engine.requestExit()
        #expect(f.engine.exitSheet == .confirmEnd)
        try f.engine.choose(.endSession)
        #expect(try f.measurements().count == 1)
    }

    @Test("Unsaved changes cannot be dropped without the explicit discard choice")
    func noSilentLoss() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        #expect(throws: EngineError.choiceNotOffered(.endSession)) { try f.engine.choose(.endSession) }
        try f.engine.requestExit()
        #expect(throws: EngineError.choiceNotOffered(.endSession)) { try f.engine.choose(.endSession) }
        #expect(f.engine.isEnded == false)
        #expect(f.engine.response == basic(1))
    }

    @Test("A choice from the other sheet is refused")
    func wrongSheet() throws {
        let f = try Fixture()
        try f.engine.requestExit()
        #expect(throws: EngineError.choiceNotOffered(.saveAndExit)) { try f.engine.choose(.saveAndExit) }
        #expect(throws: EngineError.choiceNotOffered(.discardAndExit)) { try f.engine.choose(.discardAndExit) }
        #expect(f.engine.exitSheet == .confirmEnd)
    }

    @Test("While the exit sheet is shown, the configuration is frozen")
    func sheetFreezesEdits() throws {
        let f = try Fixture()
        try f.engine.requestExit()
        #expect(f.engine.exitSheet == .confirmEnd)
        #expect(throws: EngineError.exitPending) { try f.engine.update(to: basic(1)) }
        #expect(throws: EngineError.exitPending) { try f.engine.setPosition(0.5) }
        #expect(throws: EngineError.exitPending) { try f.engine.reset() }
        #expect(f.engine.hasUnsavedChanges == false, "the confirm-end offer is still true")
        try f.engine.choose(.cancel)
        try f.engine.update(to: basic(1))
        #expect(f.engine.response == basic(1))
    }

    @Test("An ended session refuses every operation")
    func endedRefuses() throws {
        let f = try Fixture()
        try f.engine.requestExit()
        try f.engine.choose(.endSession)
        #expect(throws: EngineError.sessionEnded) { try f.engine.update(to: basic(1)) }
        #expect(throws: EngineError.sessionEnded) { try f.engine.save() }
        #expect(throws: EngineError.sessionEnded) { try f.engine.reset() }
        #expect(throws: EngineError.sessionEnded) { try f.engine.requestExit() }
        #expect(throws: EngineError.sessionEnded) { try f.engine.choose(.cancel) }
        #expect(try f.measurements().isEmpty)
    }
}

@MainActor
@Suite("Failed saves")
struct FailedSaveTests {
    @Test("A failed save throws, keeps the response, and can be retried")
    func failedSaveKeepsState() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        f.recorder.failing = true
        #expect(throws: EngineError.store(.saveFailed("disk full"))) { try f.engine.save() }
        #expect(f.engine.response == basic(1))
        #expect(f.engine.hasUnsavedChanges)
        #expect(f.engine.savedCount == 0)
        #expect(f.engine.sessionID == nil)
        #expect(f.events.isEmpty, "no celebration for a save that did not happen")

        f.recorder.failing = false
        try f.engine.save()
        #expect(try f.measurements().count == 1)
        #expect(try f.measurements()[0].response() == basic(1))
    }

    @Test("A failed save and exit keeps the sheet and the session open")
    func failedSaveAndExit() throws {
        let f = try Fixture()
        try f.engine.update(to: basic(1))
        try f.engine.requestExit()
        f.recorder.failing = true
        #expect(throws: EngineError.store(.saveFailed("disk full"))) { try f.engine.choose(.saveAndExit) }
        #expect(f.engine.exitSheet == .unsavedChanges)
        #expect(f.engine.isEnded == false)
        #expect(f.engine.response == basic(1))
    }

    @Test("A session deleted during the passation is reported, never written into")
    func sessionDeletedMeanwhile() throws {
        let f = try Fixture()
        try f.engine.save()
        let id = try #require(f.engine.sessionID)
        try f.store.clearLocalData()
        try f.engine.update(to: basic(1))
        #expect(throws: EngineError.store(.sessionNotFound(id))) { try f.engine.save() }
        #expect(f.engine.response == basic(1))
        #expect(f.engine.savedCount == 1)
        #expect(try f.measurements().isEmpty)
        #expect(try f.sessionCount() == 0)
    }
}

// MARK: Celebrations

@MainActor
@Suite("Celebration events")
struct CelebrationTests {
    @Test("Events carry no value: no case has a payload")
    func eventsHaveNoPayload() {
        #expect(CelebrationEvent.allCases.count == 2)
        for event in CelebrationEvent.allCases {
            #expect(Mirror(reflecting: event).children.isEmpty)
        }
    }

    @Test("The event sequence is the same whatever the saved values")
    func sameEventsForAnyValue() throws {
        var sequences: [[CelebrationEvent]] = []
        for d in [0.0, 4.0] {
            let f = try Fixture()
            try f.engine.update(to: basic(d))
            try f.engine.save()
            try f.engine.requestExit()
            try f.engine.choose(.endSession)
            sequences.append(f.events)
        }
        #expect(sequences[0] == [.measurementSaved, .sessionCompleted])
        #expect(sequences[0] == sequences[1])
    }

    @Test("With celebrations off, no event is emitted")
    func off() throws {
        let f = try Fixture(celebrations: false)
        try f.engine.save()
        try f.engine.requestExit()
        try f.engine.choose(.endSession)
        #expect(f.events.isEmpty)
    }

    @Test("Ending a session with no measurement completes nothing")
    func emptySessionNotCelebrated() throws {
        let f = try Fixture()
        try f.engine.requestExit()
        try f.engine.choose(.endSession)
        #expect(f.events.isEmpty)
    }
}

// MARK: Context

@MainActor
@Suite("Recorded context")
struct ContextTests {
    @Test("Duration runs from the trial's first display to the save, reset included")
    func duration() throws {
        let f = try Fixture()
        f.timer.advance(.milliseconds(4_250))
        try f.engine.save()
        f.timer.advance(.seconds(1))
        try f.engine.save()
        f.timer.advance(.seconds(2))
        try f.engine.update(to: basic(1))
        try f.engine.reset()
        f.timer.advance(.seconds(1))
        try f.engine.save()
        let durations = try f.measurements().map { try $0.context().durationMs }
        #expect(durations == [4_250, 1_000, 3_000])
    }

    @Test("The first trial counts from its reported first display, reported once")
    func durationFromDisplay() throws {
        let f = try Fixture()
        f.timer.advance(.seconds(30))  // instructions screen, not part of the trial
        f.engine.trialDisplayed()
        f.timer.advance(.seconds(2))
        f.engine.trialDisplayed()  // the view reappears: no restart
        f.timer.advance(.seconds(1))
        try f.engine.save()
        f.timer.advance(.milliseconds(1_500))
        f.setDate(t0.addingTimeInterval(1))  // keeps the two rows in order
        try f.engine.save()
        let durations = try f.measurements().map { try $0.context().durationMs }
        #expect(durations == [3_000, 1_500])
    }

    @Test("Rendering conditions are sampled at the save")
    func renderingAtSave() throws {
        let f = try Fixture()
        f.rendering.conditions.windowWidthPt = 700
        f.rendering.conditions.windowHeightPt = 500
        f.rendering.conditions.colorScheme = .dark
        try f.engine.save()
        let ctx = try f.measurements()[0].context()
        #expect(ctx.windowWidthPt == 700)
        #expect(ctx.orientation == .landscape)
        #expect(ctx.colorScheme == .dark)
        #expect(ctx.language == "fr")
        #expect(ctx.showsValue == false)
    }

    @Test("Keep position: the first trial records the default start, later trials the last answer")
    func keepPosition() throws {
        let f = try Fixture(rule: .keepPosition)
        #expect(f.engine.appliedStartRule == .defaultStart)
        try f.engine.update(to: basic(0.5))
        try f.engine.save()
        #expect(f.engine.response == basic(0.5))
        #expect(f.engine.appliedStartRule == .keepPosition)
        try f.engine.update(to: basic(3.5))
        try f.engine.save()
        let contexts = try f.measurements().map { try $0.context() }
        #expect(contexts.map(\.resetBehavior) == [.defaultStart, .keepPosition])
        #expect(contexts.map(\.startResponse) == [basic(2), basic(0.5)])
    }

    @Test("Random start: the displayed start is recorded and lies in the domain", arguments: ModalityID.allCases)
    func randomStart(modality: ModalityID) throws {
        let f = try Fixture(modality, rule: .randomStart, seed: 99)
        let start = f.engine.startResponse
        #expect(f.engine.response == start)
        #expect(f.engine.appliedStartRule == .randomStart)
        try ModalityConfig.of(modality).validate(start)
        try f.engine.save()
        let ctx = try f.measurements()[0].context()
        #expect(ctx.startResponse == start)
        #expect(ctx.resetBehavior == .randomStart)
    }

    @Test("Random starts are reproducible under a seeded generator and vary between trials")
    func randomReproducible() throws {
        let a = try Fixture(rule: .randomStart, seed: 5)
        let b = try Fixture(rule: .randomStart, seed: 5)
        var startsA: [Response] = [a.engine.startResponse]
        var startsB: [Response] = [b.engine.startResponse]
        for _ in 0..<4 {
            try a.engine.save(); startsA.append(a.engine.startResponse)
            try b.engine.save(); startsB.append(b.engine.startResponse)
        }
        #expect(startsA == startsB)
        #expect(Set(startsA.map { $0.distance!.d }).count == startsA.count)
    }
}
