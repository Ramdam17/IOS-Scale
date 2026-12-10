import ScaleInstrument
import SwiftUI

/// Classic: a sober research instrument in neutral grays.
///
/// Token values come from the design file's "Semantic" variable collection,
/// modes `classic-light` and `classic-dark`. Classic defines no Increase
/// Contrast variant: the same fills are drawn whatever the setting, which is
/// still recorded in the context. The design file's `circle/overlap` token is
/// not used, because the data dictionary specifies that the top circle is
/// opaque and hides the other where they intersect.
public struct ClassicStyle: MeasurementStyle {
    public init() {}

    public var id: StyleID { .classic }

    public var feedbackPreset: FeedbackOptions { .classicPreset }

    public func tokens(for appearance: StyleAppearance) -> StyleTokens {
        switch appearance.colorScheme {
        case .light: Self.light
        case .dark: Self.dark
        }
    }

    /// Stroke width of the stimulus circles, in points.
    static let circleStrokeWidth = 2.0

    /// The slider handle is white in both schemes, with two constant shadows.
    static let handleShadows = [
        StyleShadow(color: StylePaint(StyleColor(hex: 0x000000), opacity: 0.12), radius: 4, x: 0, y: 0.5),
        StyleShadow(color: StylePaint(StyleColor(hex: 0x000000), opacity: 0.12), radius: 13, x: 0, y: 6),
    ]

    static func slider(track: StyleColor) -> SliderAppearance {
        let paint = StylePaint(track, opacity: 0.25)
        return SliderAppearance(
            trackBeforeHandle: paint, trackAfterHandle: paint,
            trackHeight: 4, trackCornerRadius: 2,
            handleFill: StylePaint(StyleColor(hex: 0xFFFFFF)),
            handleWidth: 38, handleHeight: 24, handleCornerRadius: 12,
            handleShadows: handleShadows
        )
    }

    static func tints(_ color: StyleColor) -> [ModalityID: StyleColor] {
        Dictionary(uniqueKeysWithValues: ModalityID.allCases.map { ($0, color) })
    }

    static let light = StyleTokens(
        canvas: StyleColor(hex: 0xF5F5F7),
        card: StyleColor(hex: 0xFFFFFF),
        cardBorder: StyleColor(hex: 0xD1D1D6),
        textPrimary: StyleColor(hex: 0x1C1C1E),
        textSecondary: StyleColor(hex: 0x636366),
        textOnAccent: StyleColor(hex: 0xFFFFFF),
        accent: StyleColor(hex: 0x3A3A3C),
        success: StyleColor(hex: 0x27AE60),
        destructive: StyleColor(hex: 0xE74C3C),
        selfCircle: CircleAppearance(
            fill: StyleColor(hex: 0x636366), stroke: StyleColor(hex: 0x3A3A3C), strokeWidth: circleStrokeWidth),
        otherCircle: CircleAppearance(
            // One step darker than the system grey #8E8E93, which reaches
            // only 2.99:1 on the canvas; #8D8D91 meets the 3:1 floor for
            // graphical objects (WCAG 2.2, 1.4.11).
            fill: StyleColor(hex: 0xAEAEB2), stroke: StyleColor(hex: 0x8D8D91), strokeWidth: circleStrokeWidth),
        slider: slider(track: StyleColor(hex: 0x636366)),
        modalityTints: tints(StyleColor(hex: 0x8E8E93))
    )

    static let dark = StyleTokens(
        canvas: StyleColor(hex: 0x1C1C1E),
        card: StyleColor(hex: 0x2C2C2E),
        cardBorder: StyleColor(hex: 0x48484A),
        textPrimary: StyleColor(hex: 0xF5F5F7),
        textSecondary: StyleColor(hex: 0xAEAEB2),
        textOnAccent: StyleColor(hex: 0x1C1C1E),
        accent: StyleColor(hex: 0xD1D1D6),
        success: StyleColor(hex: 0x6BCB77),
        destructive: StyleColor(hex: 0xFF6B6B),
        selfCircle: CircleAppearance(
            fill: StyleColor(hex: 0xAEAEB2), stroke: StyleColor(hex: 0xE5E5EA), strokeWidth: circleStrokeWidth),
        otherCircle: CircleAppearance(
            fill: StyleColor(hex: 0x636366), stroke: StyleColor(hex: 0x8E8E93), strokeWidth: circleStrokeWidth),
        slider: slider(track: StyleColor(hex: 0xAEAEB2)),
        modalityTints: tints(StyleColor(hex: 0x8E8E93))
    )
}

extension StylePaint {
    /// The SwiftUI color with its opacity applied.
    public var swiftUIColor: Color { color.color.opacity(opacity) }
}

extension MeasurementStyle where Self == ClassicStyle {
    /// `.classic`, for call sites typed as `some MeasurementStyle`.
    public static var classic: ClassicStyle { ClassicStyle() }
}

extension StyleID {
    /// The style this identifier names.
    public var style: any MeasurementStyle {
        switch self {
        case .classic: ClassicStyle()
        }
    }
}
