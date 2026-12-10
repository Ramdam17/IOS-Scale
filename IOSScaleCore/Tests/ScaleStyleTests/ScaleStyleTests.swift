// Tests for ScaleStyle.
import ScaleInstrument
import Testing
@testable import ScaleStyle

/// Every shipped style, so that the invariants below cover styles added later.
let allStyles: [any MeasurementStyle] = StyleID.allCases.map(\.style)

@Suite struct StyleInvariants {
    @Test func identifiersRoundTrip() {
        for id in StyleID.allCases {
            #expect(id.style.id == id)
        }
    }

    /// Stance 1: the track is uniform, no gauge filling toward a pole.
    @Test func sliderTrackSegmentsMatch() {
        for style in allStyles {
            for appearance in StyleAppearance.all {
                let slider = style.tokens(for: appearance).slider
                #expect(slider.trackBeforeHandle == slider.trackAfterHandle, "\(style.id) \(appearance)")
            }
        }
    }

    /// Neither role is visually privileged; the two circles stay distinguishable.
    @Test func rolesNeverShareAFill() {
        for style in allStyles {
            for appearance in StyleAppearance.all {
                let tokens = style.tokens(for: appearance)
                #expect(tokens.selfCircle.fill != tokens.otherCircle.fill, "\(style.id) \(appearance)")
            }
        }
    }

    @Test func circleLookupFollowsRole() {
        for style in allStyles {
            for appearance in StyleAppearance.all {
                let tokens = style.tokens(for: appearance)
                #expect(tokens.circle(.selfCircle) == tokens.selfCircle)
                #expect(tokens.circle(.otherCircle) == tokens.otherCircle)
            }
        }
    }

    /// Both roles draw their outline at the same width.
    @Test func rolesShareStrokeWidth() {
        for style in allStyles {
            for appearance in StyleAppearance.all {
                let tokens = style.tokens(for: appearance)
                #expect(tokens.selfCircle.strokeWidth == tokens.otherCircle.strokeWidth)
            }
        }
    }

    @Test func everyModalityHasATint() {
        for style in allStyles {
            for appearance in StyleAppearance.all {
                #expect(Set(style.tokens(for: appearance).modalityTints.keys) == Set(ModalityID.allCases))
            }
        }
    }
}

@Suite struct ClassicTokens {
    let classic = ClassicStyle()

    func tokens(_ scheme: ResolvedColorScheme, contrast: Bool = false) -> StyleTokens {
        classic.tokens(for: StyleAppearance(colorScheme: scheme, increaseContrast: contrast))
    }

    /// Data dictionary: Self is the darker circle in light mode, the lighter
    /// one in dark mode.
    @Test func luminanceInvertsBetweenSchemes() {
        let light = tokens(.light)
        let dark = tokens(.dark)
        #expect(light.selfCircle.fill.relativeLuminance < light.otherCircle.fill.relativeLuminance)
        #expect(dark.selfCircle.fill.relativeLuminance > dark.otherCircle.fill.relativeLuminance)
    }

    /// Data dictionary: the two roles are not equally salient. The Self
    /// circle has the higher contrast with the canvas in both schemes, with
    /// the ratios the dictionary quotes.
    @Test func selfIsTheMoreSalientCircle() {
        for (scheme, selfRatio, otherRatio) in [(ResolvedColorScheme.light, 5.5, 2.0), (.dark, 7.7, 2.8)] {
            let t = tokens(scheme)
            let s = t.selfCircle.fill.contrastRatio(with: t.canvas)
            let o = t.otherCircle.fill.contrastRatio(with: t.canvas)
            #expect(s > o)
            #expect(abs(s - selfRatio) < 0.05 && abs(o - otherRatio) < 0.05, "\(scheme): \(s), \(o)")
        }
    }

    /// Every circle outline carries the shape: at least 3:1 against the
    /// canvas and the card, in both schemes (WCAG 2.2, 1.4.11).
    @Test func circleOutlinesMeetGraphicalContrast() {
        for scheme in ResolvedColorScheme.allCases {
            let t = tokens(scheme)
            for role in [t.selfCircle, t.otherCircle] {
                for surface in [t.canvas, t.card] {
                    let ratio = role.stroke.contrastRatio(with: surface)
                    #expect(ratio >= 3.0, "\(scheme): \(role.stroke) on \(surface) is \(ratio)")
                }
            }
        }
    }

    /// Classic defines no Increase Contrast variant.
    @Test func contrastSettingDoesNotChangeTokens() {
        for scheme in ResolvedColorScheme.allCases {
            #expect(tokens(scheme, contrast: true) == tokens(scheme, contrast: false))
        }
    }

    @Test func presetIsSober() {
        #expect(classic.feedbackPreset == .classicPreset)
        #expect(!classic.feedbackPreset.celebrations)
    }

    /// The role-color table, as read from the design file.
    @Test(arguments: [
        (ResolvedColorScheme.light, CircleRole.selfCircle, "#636366", "#3A3A3C"),
        (.light, .otherCircle, "#AEAEB2", "#8D8D91"),
        (.dark, .selfCircle, "#AEAEB2", "#E5E5EA"),
        (.dark, .otherCircle, "#636366", "#8E8E93"),
    ])
    func circleTable(scheme: ResolvedColorScheme, role: CircleRole, fill: String, stroke: String) {
        let circle = tokens(scheme).circle(role)
        #expect(circle.fill.description == fill)
        #expect(circle.stroke.description == stroke)
        #expect(circle.strokeWidth == 2)
    }

    @Test func interfaceTokensMatchDesignFile() {
        let expected: [ResolvedColorScheme: [String]] = [
            .light: ["#F5F5F7", "#FFFFFF", "#D1D1D6", "#1C1C1E", "#636366", "#FFFFFF", "#3A3A3C", "#27AE60", "#E74C3C"],
            .dark: ["#1C1C1E", "#2C2C2E", "#48484A", "#F5F5F7", "#AEAEB2", "#1C1C1E", "#D1D1D6", "#6BCB77", "#FF6B6B"],
        ]
        for (scheme, hexes) in expected {
            let t = tokens(scheme)
            let actual = [
                t.canvas, t.card, t.cardBorder, t.textPrimary, t.textSecondary,
                t.textOnAccent, t.accent, t.success, t.destructive,
            ].map(\.description)
            #expect(actual == hexes, "\(scheme)")
        }
    }

    @Test func sliderMatchesDesignFile() {
        for (scheme, track) in [(ResolvedColorScheme.light, "#636366"), (.dark, "#AEAEB2")] {
            let slider = tokens(scheme).slider
            #expect(slider.trackBeforeHandle.color.description == track)
            #expect(slider.trackBeforeHandle.opacity == 0.25)
            #expect(slider.trackHeight == 4)
            #expect(slider.handleFill == StylePaint(StyleColor(hex: 0xFFFFFF)))
            #expect(slider.handleWidth == 38 && slider.handleHeight == 24 && slider.handleCornerRadius == 12)
            let black = StyleColor(hex: 0x000000)
            #expect(slider.handleShadows == [
                StyleShadow(color: StylePaint(black, opacity: 0.12), radius: 4, x: 0, y: 0.5),
                StyleShadow(color: StylePaint(black, opacity: 0.12), radius: 13, x: 0, y: 6),
            ])
        }
    }

    /// The track paint is the secondary text color of the same scheme.
    @Test func sliderTrackFollowsSecondaryText() {
        for scheme in ResolvedColorScheme.allCases {
            let t = tokens(scheme)
            #expect(t.slider.trackBeforeHandle.color == t.textSecondary)
        }
    }

    /// Body text stays readable on the canvas and on cards (WCAG AA, 4.5:1).
    @Test func textContrast() {
        for scheme in ResolvedColorScheme.allCases {
            let t = tokens(scheme)
            for background in [t.canvas, t.card] {
                #expect(t.textPrimary.contrastRatio(with: background) >= 4.5, "\(scheme) primary")
                #expect(t.textSecondary.contrastRatio(with: background) >= 4.5, "\(scheme) secondary")
            }
            #expect(t.textOnAccent.contrastRatio(with: t.accent) >= 4.5, "\(scheme) on accent")
        }
    }
}

@Suite struct ColorMath {
    @Test func hexDescription() {
        #expect(StyleColor(hex: 0x0A0B0C).description == "#0A0B0C")
    }

    @Test func luminanceBounds() {
        #expect(StyleColor(hex: 0x000000).relativeLuminance == 0)
        #expect(abs(StyleColor(hex: 0xFFFFFF).relativeLuminance - 1) < 1e-12)
    }

    @Test func contrastIsSymmetricAndBounded() {
        let black = StyleColor(hex: 0x000000)
        let white = StyleColor(hex: 0xFFFFFF)
        #expect(abs(black.contrastRatio(with: white) - 21) < 1e-9)
        #expect(black.contrastRatio(with: white) == white.contrastRatio(with: black))
        #expect(white.contrastRatio(with: white) == 1)
    }
}
