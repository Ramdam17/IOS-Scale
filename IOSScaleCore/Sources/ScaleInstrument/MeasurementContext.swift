/// Identity of a visual style. Recorded in every measurement (stance 3).
/// Classic is the only style of this version; the style layer stays separate
/// from the engine so that others can be added without touching measurement.
public enum StyleID: String, Codable, CaseIterable, Sendable {
    case classic
}

/// The resolved appearance in effect, never the "System" setting.
public enum ResolvedColorScheme: String, Codable, CaseIterable, Sendable {
    case light
    case dark
}

/// Window orientation, from the window's aspect ratio.
public enum WindowOrientation: String, Codable, CaseIterable, Sendable {
    case portrait
    case landscape

    /// `landscape` when the window is wider than tall, else `portrait`.
    public init(windowWidth: Double, windowHeight: Double) {
        self = windowWidth > windowHeight ? .landscape : .portrait
    }
}

/// How the trial's start configuration was set. Records the rule that
/// actually applied (a `keep_position` request on a session's first trial
/// records `default_start`).
public enum ResetBehavior: String, Codable, CaseIterable, Sendable {
    case defaultStart = "default_start"
    case keepPosition = "keep_position"
    case randomStart = "random_start"
}

/// The device text size, serialized in snake_case.
public enum TextSizeCategory: String, Codable, CaseIterable, Sendable {
    case xSmall = "x_small"
    case small
    case medium
    case large
    case xLarge = "x_large"
    case xxLarge = "xx_large"
    case xxxLarge = "xxx_large"
    case accessibility1 = "accessibility_1"
    case accessibility2 = "accessibility_2"
    case accessibility3 = "accessibility_3"
    case accessibility4 = "accessibility_4"
    case accessibility5 = "accessibility_5"
}

/// Rendering circumstances captured from the device at the save. Provided by
/// the UI layer; everything here can shape a response (stance 3).
public struct RenderingConditions: Sendable, Equatable {
    public var colorScheme: ResolvedColorScheme
    public var deviceModel: String
    public var windowWidthPt: Double
    public var windowHeightPt: Double
    public var pointsPerUnit: Double
    public var increaseContrast: Bool
    public var reduceTransparency: Bool
    public var dynamicTypeSize: TextSizeCategory
    public var boldText: Bool
    public var invertColors: Bool

    public init(
        colorScheme: ResolvedColorScheme, deviceModel: String,
        windowWidthPt: Double, windowHeightPt: Double, pointsPerUnit: Double,
        increaseContrast: Bool, reduceTransparency: Bool,
        dynamicTypeSize: TextSizeCategory, boldText: Bool, invertColors: Bool
    ) {
        self.colorScheme = colorScheme
        self.deviceModel = deviceModel
        self.windowWidthPt = windowWidthPt
        self.windowHeightPt = windowHeightPt
        self.pointsPerUnit = pointsPerUnit
        self.increaseContrast = increaseContrast
        self.reduceTransparency = reduceTransparency
        self.dynamicTypeSize = dynamicTypeSize
        self.boldText = boldText
        self.invertColors = invertColors
    }

    /// Orientation derived from the window size.
    public var orientation: WindowOrientation {
        WindowOrientation(windowWidth: windowWidthPt, windowHeight: windowHeightPt)
    }
}

/// The three toggleable feedback options. Each changes what the participant
/// sees, so each is recorded (stance 3). Classic presets all three to off.
public struct FeedbackOptions: Codable, Sendable, Equatable {
    public var showsValue: Bool
    public var showsLabels: Bool
    public var celebrations: Bool

    public init(showsValue: Bool, showsLabels: Bool, celebrations: Bool) {
        self.showsValue = showsValue
        self.showsLabels = showsLabels
        self.celebrations = celebrations
    }

    /// The Classic preset: no numeric value, no verbal labels, no celebrations.
    public static let classicPreset = FeedbackOptions(showsValue: false, showsLabels: false, celebrations: false)
}

/// Passation conditions of one measurement (`docs/DATA_DICTIONARY.md`,
/// "Context fields"). Values are those in effect at the save, except
/// `startResponse` and `resetBehavior`, which describe the trial's start.
public struct MeasurementContext: Codable, Sendable, Equatable {
    public var style: StyleID
    public var colorScheme: ResolvedColorScheme
    public var showsValue: Bool
    public var showsLabels: Bool
    public var celebrations: Bool
    /// Interface language, BCP 47 (`en`, `fr`).
    public var language: String
    public var startResponse: Response
    public var resetBehavior: ResetBehavior
    /// Display of the start configuration to save, monotonic clock.
    public var durationMs: Int
    public var deviceModel: String
    public var orientation: WindowOrientation
    public var windowWidthPt: Double
    public var windowHeightPt: Double
    public var pointsPerUnit: Double
    public var increaseContrast: Bool
    public var reduceTransparency: Bool
    public var dynamicTypeSize: TextSizeCategory
    public var boldText: Bool
    public var invertColors: Bool
    public var appVersion: String
    public var schemaVersion: Int
    public var instrumentVersion: Int

    /// Assembles a context from its sources. Versions are stamped from
    /// `InstrumentVersions`; orientation is derived from the window size.
    public init(
        style: StyleID, feedback: FeedbackOptions, language: String,
        startResponse: Response, resetBehavior: ResetBehavior, durationMs: Int,
        rendering: RenderingConditions, appVersion: String
    ) {
        self.style = style
        self.colorScheme = rendering.colorScheme
        self.showsValue = feedback.showsValue
        self.showsLabels = feedback.showsLabels
        self.celebrations = feedback.celebrations
        self.language = language
        self.startResponse = startResponse
        self.resetBehavior = resetBehavior
        self.durationMs = durationMs
        self.deviceModel = rendering.deviceModel
        self.orientation = rendering.orientation
        self.windowWidthPt = rendering.windowWidthPt
        self.windowHeightPt = rendering.windowHeightPt
        self.pointsPerUnit = rendering.pointsPerUnit
        self.increaseContrast = rendering.increaseContrast
        self.reduceTransparency = rendering.reduceTransparency
        self.dynamicTypeSize = rendering.dynamicTypeSize
        self.boldText = rendering.boldText
        self.invertColors = rendering.invertColors
        self.appVersion = appVersion
        self.schemaVersion = InstrumentVersions.schema
        self.instrumentVersion = InstrumentVersions.instrument
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case style
        case colorScheme = "color_scheme"
        case showsValue = "shows_value"
        case showsLabels = "shows_labels"
        case celebrations
        case language
        case startResponse = "start_response"
        case resetBehavior = "reset_behavior"
        case durationMs = "duration_ms"
        case deviceModel = "device_model"
        case orientation
        case windowWidthPt = "window_width_pt"
        case windowHeightPt = "window_height_pt"
        case pointsPerUnit = "points_per_unit"
        case increaseContrast = "increase_contrast"
        case reduceTransparency = "reduce_transparency"
        case dynamicTypeSize = "dynamic_type_size"
        case boldText = "bold_text"
        case invertColors = "invert_colors"
        case appVersion = "app_version"
        case schemaVersion = "schema_version"
        case instrumentVersion = "instrument_version"
    }

    /// Serialized field names, in dictionary order. Changing this list is a
    /// schema change (AGENTS.md invariant 3).
    public static let fieldNames: [String] = CodingKeys.allCases.map(\.rawValue)
}
