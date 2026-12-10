import Foundation
import Observation
import OSLog
import ScaleInstrument
import ScaleStore

/// The measurement engine: one passation session of one modality.
///
/// It owns the current configuration, the start of each trial, the save, the
/// reset, and the exit flow. Views render `response` and send changes; they
/// hold no business logic. The same engine serves the nine modalities through
/// their `ModalityConfig` (AGENTS.md invariant 6).
///
/// Semantics (specification §6):
/// - The store session is created at the first successful save, never before.
/// - Every save is a real store save; a failure throws and keeps the response,
///   so a data point is either stored or reported, never silently lost.
/// - `hasUnsavedChanges` is true when the response differs from what it was
///   after the last save or reset.
/// - The exit sheet depends on unsaved changes, and its presentation state
///   lives here, cleared in one place.
@Observable
@MainActor
public final class MeasurementSession {
    // MARK: Observable state

    /// The modality measured in this session.
    public let config: ModalityConfig
    /// The configuration currently shown.
    public private(set) var response: Response
    /// The configuration the current trial started from.
    public private(set) var startResponse: Response
    /// The start rule that actually applied to the current trial. Differs
    /// from the setting on a session's first trial under `keep_position`.
    public private(set) var appliedStartRule: ResetBehavior
    /// True when the response moved since the last save or reset.
    public private(set) var hasUnsavedChanges = false
    /// Measurements saved in this session.
    public private(set) var savedCount = 0
    /// The exit sheet to present, or nil.
    public private(set) var exitSheet: ExitSheet?
    /// True once the session has ended; the UI then leaves the screen.
    public private(set) var isEnded = false

    // MARK: Dependencies and settings

    @ObservationIgnored public let settings: SessionSettings
    /// Receives value-free celebration events, only when the `celebrations`
    /// option is on.
    @ObservationIgnored public var onCelebration: ((CelebrationEvent) -> Void)?

    @ObservationIgnored private let recorder: any MeasurementRecorder
    @ObservationIgnored private let rendering: any RenderingConditionsProvider
    @ObservationIgnored private let timer: any MonotonicTimer
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var generator: AnyGenerator

    /// Identifier of the store session, nil until the first successful save.
    /// Only the identifier is kept: the store looks the session up again on
    /// each save, so a session deleted meanwhile is reported, never written
    /// into.
    @ObservationIgnored public private(set) var sessionID: UUID?
    /// Response at the last save or reset; the reference for unsaved changes.
    @ObservationIgnored private var baseline: Response
    /// The response saved last in this session, for `keep_position`.
    @ObservationIgnored private var lastSaved: Response?
    /// When the current trial's start configuration was first displayed.
    @ObservationIgnored private var trialStartedAt: Duration
    /// True once the UI reported the current trial's first display.
    @ObservationIgnored private var trialDisplayReported = false

    private static let log = Logger(subsystem: "com.remyramadour.IoS-Scale", category: "engine")

    public init(
        modality: ModalityID,
        settings: SessionSettings,
        recorder: any MeasurementRecorder,
        rendering: any RenderingConditionsProvider,
        timer: any MonotonicTimer = ContinuousTimer(),
        now: @escaping () -> Date = Date.init,
        generator: any RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        self.config = ModalityConfig.of(modality)
        self.settings = settings
        self.recorder = recorder
        self.rendering = rendering
        self.timer = timer
        self.now = now
        self.generator = AnyGenerator(generator)

        let (start, rule) = Self.start(
            for: config, rule: settings.resetBehavior, lastSaved: nil, generator: &self.generator)
        self.response = start
        self.startResponse = start
        self.appliedStartRule = rule
        self.baseline = start
        self.trialStartedAt = timer.elapsed()
    }

    // MARK: Display

    /// Reports that the current trial's start configuration is now on
    /// screen. The trial's duration counts from this moment.
    ///
    /// Until it is called, a trial counts from the moment the engine prepared
    /// it (creation, or the save that ended the previous trial). The UI calls
    /// it when the measurement screen first appears, so that time spent on
    /// screens before it is not counted; later calls in the same trial do
    /// nothing, so a view reappearing does not restart the duration.
    public func trialDisplayed() {
        guard !isEnded, !trialDisplayReported else { return }
        trialDisplayReported = true
        trialStartedAt = timer.elapsed()
    }

    // MARK: Manipulation

    /// Shows a new configuration, after checking it against the modality.
    /// An invalid configuration throws and changes nothing (never a clamp).
    public func update(to newResponse: Response) throws(EngineError) {
        guard !isEnded else { throw .sessionEnded }
        guard exitSheet == nil else { throw .exitPending }
        do { try config.validate(newResponse) } catch { throw .invalid(error) }
        response = newResponse
        hasUnsavedChanges = newResponse != baseline
    }

    /// Moves the configuration to a `position`, for slider input. Keeps the
    /// other degrees of freedom of the current configuration.
    public func setPosition(_ position: Double) throws(EngineError) {
        guard !isEnded else { throw .sessionEnded }
        guard exitSheet == nil else { throw .exitPending }
        let moved: Response
        do { moved = try config.moving(response, toPosition: position) } catch { throw .invalid(error) }
        try update(to: moved)
    }

    /// Returns to the current trial's start configuration. The trial's
    /// duration keeps counting from the first display of that configuration.
    public func reset() throws(EngineError) {
        guard !isEnded else { throw .sessionEnded }
        guard exitSheet == nil else { throw .exitPending }
        response = startResponse
        baseline = startResponse
        hasUnsavedChanges = false
    }

    // MARK: Save

    /// Saves the current configuration as one measurement, then starts the
    /// next trial according to the start rule.
    ///
    /// On failure the error is logged and thrown, and nothing changes: the
    /// response stays on screen and the save can be retried.
    public func save() throws(EngineError) {
        guard !isEnded else { throw .sessionEnded }
        let timestamp = now()
        let context = MeasurementContext(
            style: settings.style, feedback: settings.feedback, language: settings.language,
            startResponse: startResponse, resetBehavior: appliedStartRule,
            durationMs: (timer.elapsed() - trialStartedAt).wholeMilliseconds,
            rendering: rendering.currentConditions(), appVersion: settings.appVersion)
        do {
            sessionID = try recorder.record(
                response, context: context, at: timestamp, in: sessionID, stamp: settings.stamp
            ).id
        } catch {
            Self.log.error("Save failed for \(self.config.id.rawValue, privacy: .public): \(String(describing: error), privacy: .public)")
            throw .store(error)
        }
        savedCount += 1
        lastSaved = response
        celebrate(.measurementSaved)
        startNextTrial()
    }

    // MARK: Exit

    /// Asks to leave the session: presents the sheet that fits the state.
    public func requestExit() throws(EngineError) {
        guard !isEnded else { throw .sessionEnded }
        exitSheet = hasUnsavedChanges ? .unsavedChanges : .confirmEnd
    }

    /// Applies a choice from the presented exit sheet. A choice the sheet
    /// does not offer throws, so unsaved changes cannot be dropped without
    /// the explicit discard choice. If "save and exit" fails, the sheet stays
    /// presented and the error is thrown.
    public func choose(_ choice: ExitChoice) throws(EngineError) {
        guard !isEnded else { throw .sessionEnded }
        guard let sheet = exitSheet, sheet.choices.contains(choice) else {
            throw .choiceNotOffered(choice)
        }
        switch choice {
        case .cancel:
            exitSheet = nil
        case .saveAndExit:
            try save()
            end()
        case .discardAndExit, .endSession:
            end()
        }
    }

    // MARK: Private

    private func end() {
        exitSheet = nil
        isEnded = true
        if savedCount > 0 { celebrate(.sessionCompleted) }
    }

    private func celebrate(_ event: CelebrationEvent) {
        guard settings.feedback.celebrations else { return }
        onCelebration?(event)
    }

    private func startNextTrial() {
        let (start, rule) = Self.start(
            for: config, rule: settings.resetBehavior, lastSaved: lastSaved, generator: &generator)
        response = start
        startResponse = start
        appliedStartRule = rule
        baseline = start
        hasUnsavedChanges = false
        trialStartedAt = timer.elapsed()
        trialDisplayReported = false
    }

    /// The start of a trial and the rule that actually applied
    /// (`docs/DATA_DICTIONARY.md`, start rules).
    private static func start(
        for config: ModalityConfig, rule: ResetBehavior, lastSaved: Response?, generator: inout AnyGenerator
    ) -> (Response, ResetBehavior) {
        switch rule {
        case .defaultStart:
            return (config.defaultStart, .defaultStart)
        case .keepPosition:
            // The first trial has no previous response: default start,
            // recorded as such.
            guard let lastSaved else { return (config.defaultStart, .defaultStart) }
            return (lastSaved, .keepPosition)
        case .randomStart:
            return (config.randomStart(using: &generator), .randomStart)
        }
    }
}

/// Type-erased random number generator, so the engine can hold an injected
/// one (seeded in tests, the system generator in the app).
struct AnyGenerator: RandomNumberGenerator {
    private var base: any RandomNumberGenerator

    init(_ base: any RandomNumberGenerator) { self.base = base }

    mutating func next() -> UInt64 { base.next() }
}
