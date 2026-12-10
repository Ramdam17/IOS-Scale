import Foundation
import Testing
@testable import ScaleInstrument

/// Serialized names are the data contract (AGENTS.md invariant 3): these
/// tests pin them to docs/DATA_DICTIONARY.md.
@Suite struct CodingTests {
    static func keys(of response: Response) throws -> Set<String> {
        let data = try JSONEncoder().encode(response)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        return Set(object.keys)
    }

    @Test func payloadKeysMatchTheDictionary() throws {
        #expect(try Self.keys(of: .basicIOS(DistanceResponse(d: 1))) == ["modality", "d", "r"])
        #expect(try Self.keys(of: .advancedIOS(AdvancedResponse(d: 1, rSelf: 1, rOther: 1))) == ["modality", "d", "r_self", "r_other"])
        #expect(try Self.keys(of: .setMembership(SetMembershipResponse(state: .both))) == ["modality", "state", "self_position", "other_position"])
        #expect(try Self.keys(of: .proximity(ProximityResponse(selfPosition: -1, otherPosition: 1))) == ["modality", "self_position", "other_position"])
        #expect(try Self.keys(of: .observation(ObservationResponse(y: 1))) == ["modality", "y"])
    }

    @Test func serializedEnumValuesMatchTheDictionary() {
        #expect(ModalityID.allCases.map(\.rawValue) == [
            "basic_ios", "advanced_ios", "overlap", "set_membership", "proximity",
            "identification", "projection", "attribution", "observation",
        ])
        #expect(SetMembershipState.allCases.map(\.rawValue) == ["neither", "self_only", "other_only", "both"])
        #expect(ResetBehavior.allCases.map(\.rawValue) == ["default_start", "keep_position", "random_start"])
        #expect(TextSizeCategory.allCases.map(\.rawValue) == [
            "x_small", "small", "medium", "large", "x_large", "xx_large", "xxx_large",
            "accessibility_1", "accessibility_2", "accessibility_3", "accessibility_4", "accessibility_5",
        ])
    }

    @Test(arguments: ModalityID.allCases)
    func responsesRoundTripExactly(modality: ModalityID) throws {
        var generator = SeededGenerator(seed: 42)
        let config = ModalityConfig.of(modality)
        for _ in 0..<200 {
            let original = config.randomStart(using: &generator)
            let decoded = try JSONDecoder().decode(Response.self, from: JSONEncoder().encode(original))
            #expect(decoded == original)
        }
    }

    @Test func decodingAnUnknownModalityFails() {
        let data = Data(#"{"modality": "closeness", "d": 1, "r": 1}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Response.self, from: data) }
    }

    @Test func decodingAMissingFieldFails() {
        let data = Data(#"{"modality": "advanced_ios", "d": 1, "r_self": 1}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Response.self, from: data) }
    }

    /// The 21 context fields, in dictionary order (CSV group 5 plus
    /// `start_response`, which CSV group 4 carries).
    @Test func contextFieldNamesMatchTheDictionary() {
        #expect(MeasurementContext.fieldNames == [
            "style", "color_scheme", "shows_value", "shows_labels", "celebrations", "language",
            "start_response", "reset_behavior", "duration_ms", "device_model", "orientation",
            "window_width_pt", "window_height_pt", "points_per_unit", "increase_contrast",
            "reduce_transparency", "dynamic_type_size", "bold_text", "invert_colors",
            "app_version", "schema_version", "instrument_version",
        ])
    }

    @Test func contextRoundTripsAndStampsVersions() throws {
        let rendering = RenderingConditions(
            colorScheme: .dark, deviceModel: "iPad16,3", windowWidthPt: 1180, windowHeightPt: 820,
            pointsPerUnit: 52.5, increaseContrast: true, reduceTransparency: false,
            dynamicTypeSize: .accessibility2, boldText: true, invertColors: false)
        let context = MeasurementContext(
            style: .classic, feedback: .classicPreset, language: "fr",
            startResponse: .advancedIOS(AdvancedResponse(d: 2.5, rSelf: 1, rOther: 1)),
            resetBehavior: .randomStart, durationMs: 4210, rendering: rendering, appVersion: "2.0 (1)")
        #expect(context.orientation == .landscape)
        #expect(context.schemaVersion == 2)
        #expect(context.instrumentVersion == 1)
        let decoded = try JSONDecoder().decode(MeasurementContext.self, from: JSONEncoder().encode(context))
        #expect(decoded == context)
    }

    @Test func classicPresetTurnsAllFeedbackOff() {
        #expect(FeedbackOptions.classicPreset == FeedbackOptions(showsValue: false, showsLabels: false, celebrations: false))
    }
}
