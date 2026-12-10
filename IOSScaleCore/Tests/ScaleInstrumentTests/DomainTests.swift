import Testing
@testable import ScaleInstrument

/// Stance 2: out-of-domain values are loud errors, never silent clamps.
/// v1 clamped Set Membership's 0-3 code to [0, 1]; these tests make every
/// such corruption impossible to reintroduce silently.
@Suite struct DomainTests {
    @Test(arguments: equalDistanceModalities)
    func distanceOutsideItsDomainThrows(modality: ModalityID) {
        let config = ModalityConfig.of(modality)
        let domain = config.positionVariableDomain!
        for bad in [domain.lower - 0.001, domain.upper + 0.001] {
            #expect(throws: InstrumentError.outOfDomain(field: "d", value: bad, lower: domain.lower, upper: domain.upper)) {
                try config.validate(response(modality, variable: bad))
            }
        }
    }

    @Test(arguments: equalDistanceModalities)
    func radiusOtherThanOneThrows(modality: ModalityID) {
        let r = Response.distance(DistanceResponse(d: 1, r: 1.2), for: modality)!
        #expect(throws: InstrumentError.notConstant(field: "r", value: 1.2, expected: 1)) {
            try ModalityConfig.of(modality).validate(r)
        }
    }

    @Test func nonFiniteValuesThrow() {
        let basic = ModalityConfig.of(.basicIOS)
        for bad in [Double.nan, .infinity, -.infinity] {
            #expect(throws: InstrumentError.nonFinite(field: "d")) {
                try basic.validate(.basicIOS(DistanceResponse(d: bad)))
            }
        }
        #expect(throws: InstrumentError.nonFinite(field: "y")) {
            try ModalityConfig.of(.observation).validate(.observation(ObservationResponse(y: .nan)))
        }
    }

    @Test func advancedRadiiOutsideTheirRangeThrow() {
        let config = ModalityConfig.of(.advancedIOS)
        #expect(throws: InstrumentError.outOfDomain(field: "r_self", value: 0.19, lower: 0.2, upper: 2)) {
            try config.validate(.advancedIOS(AdvancedResponse(d: 1, rSelf: 0.19, rOther: 1)))
        }
        #expect(throws: InstrumentError.outOfDomain(field: "r_other", value: 2.01, lower: 0.2, upper: 2)) {
            try config.validate(.advancedIOS(AdvancedResponse(d: 1, rSelf: 1, rOther: 2.01)))
        }
        #expect(throws: InstrumentError.outOfDomain(field: "d", value: 5.5, lower: 0, upper: 5)) {
            try config.validate(.advancedIOS(AdvancedResponse(d: 5.5, rSelf: 1, rOther: 1)))
        }
    }

    @Test func proximityRejectsOverlapCrossingAndLeavingTheAxis() {
        let config = ModalityConfig.of(.proximity)
        // Overlapping circles (d < 2).
        #expect(throws: InstrumentError.outOfDomain(field: "d", value: 1.5, lower: 2, upper: 8)) {
            try config.validate(.proximity(ProximityResponse(selfPosition: -0.75, otherPosition: 0.75)))
        }
        // Crossed circles (Other left of Self).
        #expect(throws: InstrumentError.outOfDomain(field: "d", value: -3, lower: 2, upper: 8)) {
            try config.validate(.proximity(ProximityResponse(selfPosition: 1.5, otherPosition: -1.5)))
        }
        // A center off the axis.
        #expect(throws: InstrumentError.outOfDomain(field: "other_position", value: 4.5, lower: -4, upper: 4)) {
            try config.validate(.proximity(ProximityResponse(selfPosition: 0, otherPosition: 4.5)))
        }
    }

    @Test func setMembershipPositionsMustMatchTheState() {
        let config = ModalityConfig.of(.setMembership)
        let forged = SetMembershipResponse(state: .both, selfPosition: -4.25, otherPosition: 4.25)
        #expect(throws: InstrumentError.inconsistentSetMembership(state: .both, selfPosition: -4.25, otherPosition: 4.25)) {
            try config.validate(.setMembership(forged))
        }
        for state in SetMembershipState.allCases {
            #expect(throws: Never.self) { try config.validate(.setMembership(SetMembershipResponse(state: state))) }
        }
    }

    @Test func aResponseOfAnotherModalityIsRejected() {
        #expect(throws: InstrumentError.modalityMismatch(expected: .identification, found: .basicIOS)) {
            try ModalityConfig.of(.identification).validate(.basicIOS(DistanceResponse(d: 1)))
        }
    }

    @Test func domainEndpointsAreAccepted() throws {
        for config in ModalityConfig.all where !config.isCategorical {
            let domain = config.positionVariableDomain!
            try config.validate(response(config.id, variable: domain.lower))
            try config.validate(response(config.id, variable: domain.upper))
        }
    }
}
