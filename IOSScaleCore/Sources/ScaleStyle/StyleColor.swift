import SwiftUI

/// An opaque sRGB color, stored as 8-bit components so that token values
/// compare exactly with the design file (`#636366`).
public struct StyleColor: Sendable, Hashable, CustomStringConvertible {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    /// From a 24-bit hex value, such as `0x636366`.
    public init(hex: UInt32) {
        red = UInt8((hex >> 16) & 0xFF)
        green = UInt8((hex >> 8) & 0xFF)
        blue = UInt8(hex & 0xFF)
    }

    /// `#RRGGBB`.
    public var description: String {
        "#" + [red, green, blue].map { String(format: "%02X", $0) }.joined()
    }

    /// WCAG 2 relative luminance, in [0, 1].
    /// (https://www.w3.org/TR/WCAG21/#dfn-relative-luminance)
    public var relativeLuminance: Double {
        func linear(_ c: UInt8) -> Double {
            let s = Double(c) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG 2 contrast ratio with another color, in [1, 21].
    public func contrastRatio(with other: StyleColor) -> Double {
        let (a, b) = (relativeLuminance, other.relativeLuminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The SwiftUI color, in the sRGB color space.
    public var color: Color {
        Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }
}
