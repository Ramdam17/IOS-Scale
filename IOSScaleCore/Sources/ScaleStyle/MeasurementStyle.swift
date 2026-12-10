import ScaleInstrument
import SwiftUI

/// The rendering conditions a style resolves its tokens for. Both are
/// recorded with every measurement (`color_scheme`, `increase_contrast`).
public struct StyleAppearance: Sendable, Hashable {
    public var colorScheme: ResolvedColorScheme
    public var increaseContrast: Bool

    public init(colorScheme: ResolvedColorScheme, increaseContrast: Bool) {
        self.colorScheme = colorScheme
        self.increaseContrast = increaseContrast
    }

    /// Every combination, for exhaustive tests and previews.
    public static let all: [StyleAppearance] = ResolvedColorScheme.allCases.flatMap { scheme in
        [false, true].map { StyleAppearance(colorScheme: scheme, increaseContrast: $0) }
    }
}

/// How one circle is drawn. Flat by construction: one solid fill and one
/// stroke, with no field that could hold a gradient, shadow or glow
/// (`docs/DATA_DICTIONARY.md`, circle fills). The same appearance applies in
/// every state, dragging included, so nothing in it can depend on the value.
public struct CircleAppearance: Sendable, Hashable {
    public var fill: StyleColor
    public var stroke: StyleColor
    /// Stroke width in points, independent of the canonical scale.
    public var strokeWidth: Double

    public init(fill: StyleColor, stroke: StyleColor, strokeWidth: Double) {
        self.fill = fill
        self.stroke = stroke
        self.strokeWidth = strokeWidth
    }
}

/// A painted color with its opacity, for the few interface tokens that are
/// translucent in the design file. Circle fills never use it: they are opaque.
public struct StylePaint: Sendable, Hashable {
    public var color: StyleColor
    /// Opacity in [0, 1].
    public var opacity: Double

    public init(_ color: StyleColor, opacity: Double = 1) {
        self.color = color
        self.opacity = opacity
    }
}

/// A drop shadow, constant across states and values.
public struct StyleShadow: Sendable, Hashable {
    public var color: StylePaint
    public var radius: Double
    public var x: Double
    public var y: Double

    public init(color: StylePaint, radius: Double, x: Double, y: Double) {
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
    }
}

/// How the position slider is drawn. Stance 1: the track is uniform, with no
/// gauge filling toward a pole. The segment before the handle and the one
/// after it are separate fields so that a test can check a style sets them to
/// the same paint. Nothing here varies with the position or the drag state.
public struct SliderAppearance: Sendable, Hashable {
    public var trackBeforeHandle: StylePaint
    public var trackAfterHandle: StylePaint
    public var trackHeight: Double
    public var trackCornerRadius: Double
    public var handleFill: StylePaint
    public var handleWidth: Double
    public var handleHeight: Double
    public var handleCornerRadius: Double
    public var handleShadows: [StyleShadow]

    public init(
        trackBeforeHandle: StylePaint, trackAfterHandle: StylePaint,
        trackHeight: Double, trackCornerRadius: Double,
        handleFill: StylePaint, handleWidth: Double, handleHeight: Double,
        handleCornerRadius: Double, handleShadows: [StyleShadow]
    ) {
        self.trackBeforeHandle = trackBeforeHandle
        self.trackAfterHandle = trackAfterHandle
        self.trackHeight = trackHeight
        self.trackCornerRadius = trackCornerRadius
        self.handleFill = handleFill
        self.handleWidth = handleWidth
        self.handleHeight = handleHeight
        self.handleCornerRadius = handleCornerRadius
        self.handleShadows = handleShadows
    }
}

/// The resolved tokens of a style for one appearance.
public struct StyleTokens: Sendable, Hashable {
    public var canvas: StyleColor
    public var card: StyleColor
    public var cardBorder: StyleColor
    public var textPrimary: StyleColor
    public var textSecondary: StyleColor
    public var textOnAccent: StyleColor
    public var accent: StyleColor
    public var success: StyleColor
    public var destructive: StyleColor
    public var selfCircle: CircleAppearance
    public var otherCircle: CircleAppearance
    public var slider: SliderAppearance
    /// Tint identifying each modality in navigation (never on the stimulus).
    public var modalityTints: [ModalityID: StyleColor]

    /// The appearance of a circle by role.
    public func circle(_ role: CircleRole) -> CircleAppearance {
        switch role {
        case .selfCircle: selfCircle
        case .otherCircle: otherCircle
        }
    }
}

/// A visual style over the shared measurement engine. A style changes how
/// the stimulus and the interface look, never the geometry, the engine or
/// the data (AGENTS.md).
public protocol MeasurementStyle: Sendable {
    /// The identifier recorded in `context.style`.
    var id: StyleID { get }
    /// The feedback options this style presets.
    var feedbackPreset: FeedbackOptions { get }
    /// The tokens for an appearance.
    func tokens(for appearance: StyleAppearance) -> StyleTokens
}

/// Spacing and corner radii, in points, shared by every appearance
/// (Figma collection "Layout").
public enum StyleLayout {
    public static let spacingXXS = 4.0
    public static let spacingXS = 8.0
    public static let spacingSM = 12.0
    public static let spacingMD = 16.0
    public static let spacingLG = 24.0
    public static let spacingXL = 32.0
    public static let spacingXXL = 48.0
    public static let radiusXS = 4.0
    public static let radiusSM = 10.0
    public static let radiusMD = 16.0
    public static let radiusLG = 20.0
}
