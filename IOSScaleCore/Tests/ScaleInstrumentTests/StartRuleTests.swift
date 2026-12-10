import Testing
@testable import ScaleInstrument

/// Start rules of docs/DATA_DICTIONARY.md: default start at position 0.5 (no
/// pole as anchor), random start uniform over the whole domain (v1 drew from
/// a truncated 0.2-0.8 range).
@Suite struct StartRuleTests {
    @Test(arguments: ModalityID.allCases)
    func defaultStartIsValidAndCentered(modality: ModalityID) throws {
        let config = ModalityConfig.of(modality)
        let start = config.defaultStart
        try config.validate(start)
        if config.isCategorical {
            #expect(start == .setMembership(SetMembershipResponse(state: .neither)))
        } else {
            #expect(try config.position(of: start) == 0.5)
        }
    }

    @Test func defaultStartsMatchTheDictionary() {
        #expect(ModalityConfig.of(.basicIOS).defaultStart == .basicIOS(DistanceResponse(d: 2)))
        #expect(ModalityConfig.of(.advancedIOS).defaultStart == .advancedIOS(AdvancedResponse(d: 2.5, rSelf: 1, rOther: 1)))
        #expect(ModalityConfig.of(.overlap).defaultStart == .overlap(DistanceResponse(d: 1)))
        #expect(ModalityConfig.of(.proximity).defaultStart == .proximity(ProximityResponse(selfPosition: -2.5, otherPosition: 2.5)))
        #expect(ModalityConfig.of(.observation).defaultStart == .observation(ObservationResponse(y: 2.25)))
    }

    /// 2000 seeded draws per modality: every draw is valid, and the draws
    /// reach both ends of the domain (beyond v1's 0.2-0.8 truncation).
    @Test(arguments: ModalityID.allCases.filter { $0 != .setMembership })
    func randomStartCoversTheWholeDomain(modality: ModalityID) throws {
        let config = ModalityConfig.of(modality)
        var generator = SeededGenerator(seed: 0x15C0_A1E)
        var positions: [Double] = []
        for _ in 0..<2000 {
            let start = config.randomStart(using: &generator)
            positions.append(try #require(try config.position(of: start)))
        }
        #expect(positions.min()! < 0.02)
        #expect(positions.max()! > 0.98)
        let mean = positions.reduce(0, +) / Double(positions.count)
        #expect(abs(mean - 0.5) < 0.03)
    }

    @Test func advancedRandomStartDrawsRadiiIndependentlyOverTheirRange() throws {
        let config = ModalityConfig.of(.advancedIOS)
        var generator = SeededGenerator(seed: 7)
        var selfRadii: [Double] = []
        var otherRadii: [Double] = []
        for _ in 0..<2000 {
            guard case .advancedIOS(let p) = config.randomStart(using: &generator) else {
                Issue.record("wrong case"); return
            }
            try config.validate(.advancedIOS(p))
            selfRadii.append(p.rSelf)
            otherRadii.append(p.rOther)
        }
        #expect(selfRadii.min()! < 0.25 && selfRadii.max()! > 1.95)
        #expect(otherRadii.min()! < 0.25 && otherRadii.max()! > 1.95)
        #expect(selfRadii != otherRadii)
    }

    @Test func proximityRandomStartIsCentered() {
        let config = ModalityConfig.of(.proximity)
        var generator = SeededGenerator(seed: 11)
        for _ in 0..<500 {
            guard case .proximity(let p) = config.randomStart(using: &generator) else {
                Issue.record("wrong case"); return
            }
            #expect(p.midpoint == 0)
        }
    }

    @Test func setMembershipRandomStartDrawsAllFourStates() {
        let config = ModalityConfig.of(.setMembership)
        var generator = SeededGenerator(seed: 3)
        var counts: [SetMembershipState: Int] = [:]
        for _ in 0..<4000 {
            guard case .setMembership(let p) = config.randomStart(using: &generator) else {
                Issue.record("wrong case"); return
            }
            counts[p.state, default: 0] += 1
        }
        #expect(counts.count == 4)
        for count in counts.values {
            #expect(abs(count - 1000) < 120)
        }
    }
}
