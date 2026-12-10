import Testing
@testable import ScaleInstrument

/// `position` golden values, monotonicity and tangency, against
/// docs/DATA_DICTIONARY.md "Per-modality geometry and response payloads".
@Suite struct PositionTests {
    /// (modality, position variable, expected position): the poles and the
    /// midpoint of each continuous modality, straight from the dictionary.
    static let golden: [(ModalityID, Double, Double)] = [
        (.basicIOS, 4, 0), (.basicIOS, 2, 0.5), (.basicIOS, 0, 1),
        (.identification, 4, 0), (.identification, 0, 1),
        (.projection, 4, 0), (.projection, 0, 1),
        (.attribution, 4, 0), (.attribution, 1, 0.75),
        (.advancedIOS, 5, 0), (.advancedIOS, 2.5, 0.5), (.advancedIOS, 0, 1),
        (.overlap, 2, 0), (.overlap, 1, 0.5), (.overlap, 0, 1),
        (.proximity, 8, 0), (.proximity, 5, 0.5), (.proximity, 2, 1),
        (.observation, 4.5, 0), (.observation, 2.25, 0.5), (.observation, 0, 1),
    ]

    @Test(arguments: golden.indices)
    func goldenValues(index: Int) throws {
        let (modality, v, expected) = Self.golden[index]
        let p = try ModalityConfig.of(modality).position(of: response(modality, variable: v))
        #expect(p == expected, "\(modality) at \(v)")
    }

    @Test(arguments: ModalityID.allCases.filter { $0 != .setMembership })
    func positionIsStrictlyDecreasingInItsVariableAndSpansZeroToOne(modality: ModalityID) throws {
        let config = ModalityConfig.of(modality)
        let positions = try samples(config.positionVariableDomain!).map {
            try #require(try config.position(of: response(modality, variable: $0)))
        }
        #expect(positions.first == 1)
        #expect(positions.last == 0)
        for (a, b) in zip(positions, positions.dropFirst()) {
            #expect(a > b)
        }
    }

    /// Equal circles touch at d = 2: position 0.5 on the [0, 4] modalities,
    /// so separated and overlapping states each take half the continuum.
    @Test(arguments: [ModalityID.basicIOS, .identification, .projection, .attribution])
    func equalCircleTangencyIsAtTheMiddle(modality: ModalityID) throws {
        #expect(try ModalityConfig.of(modality).position(of: response(modality, variable: 2)) == 0.5)
    }

    @Test func advancedTangencyWithUnitRadiiIsAtPointSix() throws {
        let p = try ModalityConfig.of(.advancedIOS).position(of: response(.advancedIOS, variable: 2))
        #expect(abs(p! - 0.6) < 1e-12)
    }

    @Test func overlapStartsAtTangency() throws {
        // Overlap's 0 pole is tangent circles, not separated ones.
        let config = ModalityConfig.of(.overlap)
        #expect(config.positionVariableDomain!.upper == 2 * CanonicalGeometry.baseRadius)
    }

    @Test func advancedRadiiDoNotEnterPosition() throws {
        let config = ModalityConfig.of(.advancedIOS)
        let small = try config.position(of: .advancedIOS(AdvancedResponse(d: 1.83, rSelf: 0.2, rOther: 2.0)))
        let large = try config.position(of: .advancedIOS(AdvancedResponse(d: 1.83, rSelf: 2.0, rOther: 0.2)))
        #expect(small == large)
    }

    @Test func proximityPositionIgnoresWhereThePairSitsOnTheAxis() throws {
        let config = ModalityConfig.of(.proximity)
        let left = try config.position(of: .proximity(ProximityResponse(selfPosition: -4, otherPosition: -1)))
        let right = try config.position(of: .proximity(ProximityResponse(selfPosition: 1, otherPosition: 4)))
        #expect(left == right)
    }

    @Test func setMembershipHasNoPosition() throws {
        for state in SetMembershipState.allCases {
            let p = try ModalityConfig.of(.setMembership).position(of: .setMembership(SetMembershipResponse(state: state)))
            #expect(p == nil)
        }
    }

    @Test(arguments: ModalityID.allCases.filter { $0 != .setMembership })
    func movingToAPositionInvertsPosition(modality: ModalityID) throws {
        let config = ModalityConfig.of(modality)
        for target in samples(ClosedDomain(0, 1), count: 20) {
            let moved = try config.moving(config.defaultStart, toPosition: target)
            let p = try #require(try config.position(of: moved))
            #expect(abs(p - target) < 1e-12, "\(modality) to \(target)")
        }
    }

    @Test func movingKeepsAdvancedRadii() throws {
        let config = ModalityConfig.of(.advancedIOS)
        let moved = try config.moving(.advancedIOS(AdvancedResponse(d: 1, rSelf: 0.7, rOther: 1.6)), toPosition: 0.2)
        #expect(moved == .advancedIOS(AdvancedResponse(d: 4, rSelf: 0.7, rOther: 1.6)))
    }

    @Test func movingIsRefusedOnCategoricalAndOutsideZeroOne() {
        let set = ModalityConfig.of(.setMembership)
        #expect(throws: InstrumentError.categorical(modality: .setMembership)) {
            try set.moving(set.defaultStart, toPosition: 0.5)
        }
        let basic = ModalityConfig.of(.basicIOS)
        #expect(throws: InstrumentError.outOfDomain(field: "position", value: 1.01, lower: 0, upper: 1)) {
            try basic.moving(basic.defaultStart, toPosition: 1.01)
        }
    }
}
