import Testing
@testable import ScaleInstrument

/// Canonical layout: who moves, who is drawn on top, and that the whole
/// domain fits in the modality's bounds (so rendering never crops it).
@Suite struct SceneTests {
    @Test func symmetricPairMovesBothCirclesAndDrawsOtherOnTop() throws {
        let scene = try ModalityConfig.of(.basicIOS).scene(for: .basicIOS(DistanceResponse(d: 3)))
        #expect(scene.circles.map(\.role) == [.selfCircle, .otherCircle])
        #expect(scene.circle(.selfCircle)?.center == CanonicalPoint(x: -1.5, y: 0))
        #expect(scene.circle(.otherCircle)?.center == CanonicalPoint(x: 1.5, y: 0))
    }

    @Test func identificationKeepsSelfStillAndDrawsOtherOnTop() throws {
        let config = ModalityConfig.of(.identification)
        for d in samples(CanonicalGeometry.distance) {
            let scene = try config.scene(for: .identification(DistanceResponse(d: d)))
            #expect(scene.circle(.selfCircle)?.center == CanonicalPoint(x: -2, y: 0))
            #expect(scene.circle(.otherCircle)?.center.x == -2 + d)
            #expect(scene.circles.last?.role == .otherCircle)
        }
    }

    @Test func projectionKeepsOtherStillAndDrawsSelfOnTop() throws {
        let config = ModalityConfig.of(.projection)
        for d in samples(CanonicalGeometry.distance) {
            let scene = try config.scene(for: .projection(DistanceResponse(d: d)))
            #expect(scene.circle(.otherCircle)?.center == CanonicalPoint(x: 2, y: 0))
            #expect(scene.circle(.selfCircle)?.center.x == 2 - d)
            #expect(scene.circles.last?.role == .selfCircle)
        }
    }

    /// Fixed-diameter circles (stance 5): no radius depends on the response,
    /// except the participant-set radii of advanced_ios. v1 shrank or grew
    /// circles with the value in identification, projection and attribution.
    @Test(arguments: ModalityID.allCases.filter { $0 != .advancedIOS && $0 != .setMembership })
    func radiiNeverDependOnTheResponse(modality: ModalityID) throws {
        let config = ModalityConfig.of(modality)
        for v in samples(config.positionVariableDomain!) {
            let scene = try config.scene(for: response(modality, variable: v))
            #expect(scene.circles.allSatisfy { $0.radius == CanonicalGeometry.baseRadius })
        }
    }

    @Test func setMembershipBothInsideIsSeparatedOnEveryDevice() throws {
        // v1: overlapping on iPhone, separated on iPad.
        let scene = try ModalityConfig.of(.setMembership).scene(for: .setMembership(SetMembershipResponse(state: .both)))
        let gap = scene.circle(.otherCircle)!.center.x - scene.circle(.selfCircle)!.center.x
        #expect(gap == 2.5)
        let frame = try #require(scene.frame)
        #expect(scene.circles.allSatisfy { frame.contains($0.bounds) })
    }

    @Test func setMembershipOutsideSlotsLieOutsideTheSet() throws {
        let scene = try ModalityConfig.of(.setMembership).scene(for: .setMembership(SetMembershipResponse(state: .neither)))
        let frame = try #require(scene.frame)
        for circle in scene.circles {
            #expect(circle.bounds.maxX < frame.minX || circle.bounds.minX > frame.maxX)
        }
    }

    @Test func observationSelfGoesFromFullyBelowTheFrameToLevelWithOther() throws {
        let config = ModalityConfig.of(.observation)
        let outside = try config.scene(for: .observation(ObservationResponse(y: 4.5)))
        let frame = try #require(outside.frame)
        #expect(outside.circle(.selfCircle)!.bounds.minY > frame.maxY)
        let inside = try config.scene(for: .observation(ObservationResponse(y: 0)))
        #expect(inside.circle(.selfCircle)!.center.y == inside.circle(.otherCircle)!.center.y)
        #expect(frame.contains(inside.circle(.selfCircle)!.bounds))
        #expect(inside.circles.last?.role == .selfCircle)
    }

    /// Every scene over the whole domain fits the modality's bounds, and the
    /// bounds are tight (reached by some scene), so the uniform scale is as
    /// large as possible without cropping.
    @Test(arguments: ModalityID.allCases)
    func scenesFitTheirBoundsAndTheBoundsAreTight(modality: ModalityID) throws {
        let config = ModalityConfig.of(modality)
        var responses: [Response]
        switch modality {
        case .setMembership:
            responses = SetMembershipState.allCases.map { .setMembership(SetMembershipResponse(state: $0)) }
        case .advancedIOS:
            responses = samples(CanonicalGeometry.advancedDistance, count: 10).flatMap { d in
                samples(CanonicalGeometry.advancedRadius, count: 6).map { r in
                    Response.advancedIOS(AdvancedResponse(d: d, rSelf: r, rOther: r))
                }
            }
        case .proximity:
            responses = samples(CanonicalGeometry.proximityAxis, count: 16).flatMap { s in
                samples(CanonicalGeometry.proximityAxis, count: 16).compactMap { o in
                    let p = Response.proximity(ProximityResponse(selfPosition: s, otherPosition: o))
                    return (try? config.validate(p)) == nil ? nil : p
                }
            }
        default:
            responses = samples(config.positionVariableDomain!).map { response(modality, variable: $0) }
        }
        let scenes = try responses.map { try config.scene(for: $0) }
        for scene in scenes {
            #expect(config.bounds.contains(scene.bounds))
        }
        let union = scenes.map(\.bounds)
        #expect(union.map(\.minX).min() == config.bounds.minX)
        #expect(union.map(\.maxX).max() == config.bounds.maxX)
        #expect(union.map(\.minY).min() == config.bounds.minY)
        #expect(union.map(\.maxY).max() == config.bounds.maxY)
    }

    @Test func proximitySliderKeepsTheMidpointUntilTheAxisEnds() throws {
        let start = ProximityResponse(selfPosition: -3, otherPosition: -1)  // midpoint -2
        #expect(try start.settingDistance(3) == ProximityResponse(selfPosition: -3.5, otherPosition: -0.5))
        // d = 6 around -2 would put Self at -5: the midpoint moves to -1.
        #expect(try start.settingDistance(6) == ProximityResponse(selfPosition: -4, otherPosition: 2))
        #expect(throws: InstrumentError.outOfDomain(field: "d", value: 1, lower: 2, upper: 8)) {
            try start.settingDistance(1)
        }
    }

    /// The midpoint rule computes centers in floating point. A sweep over
    /// slider positions and starting midpoints, the axis ends included,
    /// checks that every result is valid, so a legitimate slider input never
    /// raises an out-of-domain error by one ulp.
    @Test func proximitySliderSweepStaysInDomain() throws {
        let config = ModalityConfig.of(.proximity)
        let starts = stride(from: -3.0, through: 3.0, by: 0.37).map {
            ProximityResponse(selfPosition: $0 - 1, otherPosition: $0 + 1)
        } + [ProximityResponse(selfPosition: -4, otherPosition: -2), ProximityResponse(selfPosition: 2, otherPosition: 4)]
        for start in starts {
            var current = Response.proximity(start)
            for step in 0...1_000 {
                let position = Double(step) / 1_000
                current = try config.moving(current, toPosition: position)
                try config.validate(current)
                let measured = try #require(try config.position(of: current))
                #expect(abs(measured - position) < 1e-12)
            }
        }
    }
}
