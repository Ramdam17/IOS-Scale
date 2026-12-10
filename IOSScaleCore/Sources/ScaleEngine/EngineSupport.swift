import Foundation
import ScaleInstrument
import ScaleStore

// MARK: Celebration events

/// A value-neutral event that a style may celebrate (stance 1: "celebrate
/// the act of measuring, never the measured value").
///
/// The type has no associated value and no stored property, so an event
/// cannot carry a position or any other trace of the response: the stance is
/// enforced by the type system, not only by review.
public enum CelebrationEvent: Sendable, Equatable, CaseIterable {
    /// A measurement was saved.
    case measurementSaved
    /// A session holding at least one measurement was ended.
    case sessionCompleted
}

// MARK: Exit flow

/// The exit sheet the engine asks the UI to present.
public enum ExitSheet: Sendable, Equatable {
    /// The response moved since the last save or reset: save and exit,
    /// discard and exit, or cancel.
    case unsavedChanges
    /// Nothing unsaved: end the session, or cancel.
    case confirmEnd

    /// The choices this sheet offers, in display order.
    public var choices: [ExitChoice] {
        switch self {
        case .unsavedChanges: [.saveAndExit, .discardAndExit, .cancel]
        case .confirmEnd: [.endSession, .cancel]
        }
    }
}

/// A choice on the exit sheet.
public enum ExitChoice: Sendable, Equatable, CaseIterable {
    case saveAndExit
    case discardAndExit
    case endSession
    case cancel
}

// MARK: Errors

/// A failure of an engine operation. Never swallowed: the UI shows it, with a
/// retry where one makes sense.
public enum EngineError: Error, Equatable, Sendable {
    /// The requested configuration violates the instrument. Nothing changed.
    case invalid(InstrumentError)
    /// The store refused the measurement. The response is kept for a retry.
    case store(StoreError)
    /// The choice is not offered by the sheet currently presented (or no
    /// sheet is presented).
    case choiceNotOffered(ExitChoice)
    /// The session has already ended.
    case sessionEnded
    /// The exit sheet is presented: the configuration is frozen until a
    /// choice is made, so the sheet's offer stays true to the state.
    case exitPending
}

// MARK: Injected dependencies

/// Writes measurements. `SessionStore` is the real implementation; tests use
/// doubles, including one whose saves fail.
@MainActor
public protocol MeasurementRecorder {
    func record(
        _ response: Response, context: MeasurementContext, at timestamp: Date,
        in sessionID: UUID?, stamp: SessionStamp
    ) throws(StoreError) -> SessionModel
}

extension SessionStore: MeasurementRecorder {}

/// Supplies the rendering circumstances at the moment of a save (window,
/// scale, color scheme, accessibility settings). The UI layer implements it.
@MainActor
public protocol RenderingConditionsProvider {
    func currentConditions() -> RenderingConditions
}

/// A monotonic time source for trial durations, unaffected by wall-clock
/// changes. Returns the time elapsed since an arbitrary fixed origin.
public protocol MonotonicTimer {
    func elapsed() -> Duration
}

/// The production timer, on `ContinuousClock` (which keeps counting while
/// the device sleeps, so a duration is real elapsed time).
public struct ContinuousTimer: MonotonicTimer {
    private let origin = ContinuousClock.now

    public init() {}

    public func elapsed() -> Duration { origin.duration(to: .now) }
}

/// Settings fixed for the length of a session. They are researcher settings,
/// out of reach during a passation, so they cannot change mid-session.
public struct SessionSettings: Sendable, Equatable {
    public var style: StyleID
    public var feedback: FeedbackOptions
    /// Interface language, BCP 47 (`en`, `fr`).
    public var language: String
    /// The rule that starts each trial.
    public var resetBehavior: ResetBehavior
    public var appVersion: String
    public var stamp: SessionStamp

    public init(
        style: StyleID, feedback: FeedbackOptions, language: String,
        resetBehavior: ResetBehavior, appVersion: String, stamp: SessionStamp
    ) {
        self.style = style
        self.feedback = feedback
        self.language = language
        self.resetBehavior = resetBehavior
        self.appVersion = appVersion
        self.stamp = stamp
    }
}

extension Duration {
    /// Whole milliseconds, truncated.
    var wholeMilliseconds: Int {
        let (seconds, attoseconds) = components
        return Int(seconds) * 1_000 + Int(attoseconds / 1_000_000_000_000_000)
    }
}
