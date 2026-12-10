/// How the parts of a stimulus move. A constant of each modality, documented
/// under instrument_version; never recorded per measurement, because the
/// participant does not choose it.
public enum StimulusMotion: Sendable, Equatable {
    /// Both circles move symmetrically about the center; Other on top.
    case symmetricPair
    /// One circle moves toward the other, which stays put; the mover is drawn
    /// on top.
    case moverTowardStationary(mover: CircleRole)
    /// Each circle moves on the horizontal axis; circles never overlap.
    case freeAxis
    /// Each circle snaps into or out of a set rectangle.
    case snapSlots
    /// Self moves vertically into a scene frame that contains Other.
    case verticalEntry
}

/// The declarative definition of one modality: its geometry, domain,
/// `position` function, start rules and scene layout.
///
/// One engine, nine configurations (AGENTS.md invariant 6): a new modality is
/// a new configuration plus tests, never a forked view or view model. All
/// methods are pure and device-independent; nothing here takes a screen size.
///
/// Example:
/// ```swift
/// let config = ModalityConfig.of(.basicIOS)
/// let p = try config.position(of: .basicIOS(DistanceResponse(d: 2)))  // 0.5
/// ```
public struct ModalityConfig: Sendable, Identifiable {
    public let id: ModalityID
    public let motion: StimulusMotion

    private init(id: ModalityID, motion: StimulusMotion) {
        self.id = id
        self.motion = motion
    }

    /// The configuration of a modality.
    public static func of(_ id: ModalityID) -> ModalityConfig {
        switch id {
        case .basicIOS, .advancedIOS, .overlap, .attribution:
            ModalityConfig(id: id, motion: .symmetricPair)
        case .identification:
            ModalityConfig(id: id, motion: .moverTowardStationary(mover: .otherCircle))
        case .projection:
            ModalityConfig(id: id, motion: .moverTowardStationary(mover: .selfCircle))
        case .proximity:
            ModalityConfig(id: id, motion: .freeAxis)
        case .setMembership:
            ModalityConfig(id: id, motion: .snapSlots)
        case .observation:
            ModalityConfig(id: id, motion: .verticalEntry)
        }
    }

    /// All nine configurations, in `ModalityID.allCases` order.
    public static let all: [ModalityConfig] = ModalityID.allCases.map(of)

    /// Whether the modality is categorical (no `position`).
    public var isCategorical: Bool { id == .setMembership }

    /// Domain of the variable that `position` is a coordinate of: the center
    /// distance (proximity: contact to maximal separation), or Self's vertical
    /// distance (observation). Nil for categorical modalities.
    public var positionVariableDomain: ClosedDomain? {
        switch id {
        case .basicIOS, .identification, .projection, .attribution: CanonicalGeometry.distance
        case .advancedIOS: CanonicalGeometry.advancedDistance
        case .overlap: CanonicalGeometry.overlapDistance
        case .proximity: CanonicalGeometry.proximityDistance
        case .observation: CanonicalGeometry.observationY
        case .setMembership: nil
        }
    }

    // MARK: Validation

    /// Throws unless `response` belongs to this modality and lies in its
    /// domain. Never clamps (stance 2).
    public func validate(_ response: Response) throws(InstrumentError) {
        guard response.modality == id else {
            throw .modalityMismatch(expected: id, found: response.modality)
        }
        switch response {
        case .basicIOS(let p), .overlap(let p), .identification(let p),
             .projection(let p), .attribution(let p):
            guard p.r.isFinite else { throw .nonFinite(field: "r") }
            guard p.r == CanonicalGeometry.baseRadius else {
                throw .notConstant(field: "r", value: p.r, expected: CanonicalGeometry.baseRadius)
            }
            try positionVariableDomain!.validate(p.d, field: "d")
        case .advancedIOS(let p):
            try CanonicalGeometry.advancedDistance.validate(p.d, field: "d")
            try CanonicalGeometry.advancedRadius.validate(p.rSelf, field: "r_self")
            try CanonicalGeometry.advancedRadius.validate(p.rOther, field: "r_other")
        case .setMembership(let p):
            guard p.selfPosition.isFinite else { throw .nonFinite(field: "self_position") }
            guard p.otherPosition.isFinite else { throw .nonFinite(field: "other_position") }
            let slots = SetMembershipResponse.slots(for: p.state)
            guard p.selfPosition == slots.selfX, p.otherPosition == slots.otherX else {
                throw .inconsistentSetMembership(
                    state: p.state, selfPosition: p.selfPosition, otherPosition: p.otherPosition)
            }
        case .proximity(let p):
            try CanonicalGeometry.proximityAxis.validate(p.selfPosition, field: "self_position")
            try CanonicalGeometry.proximityAxis.validate(p.otherPosition, field: "other_position")
            try CanonicalGeometry.proximityDistance.validate(p.d, field: "d")
        case .observation(let p):
            try CanonicalGeometry.observationY.validate(p.y, field: "y")
        }
    }

    // MARK: Position

    /// The `position` coordinate of a response, in [0, 1]: 0 at the pole
    /// where the position variable is largest (separation, Self below the
    /// frame), 1 where it is smallest (concentric, contact, level with
    /// Other). Nil for categorical modalities. Throws on invalid responses.
    ///
    /// A coordinate, never a score (stance 2).
    public func position(of response: Response) throws(InstrumentError) -> Double? {
        try validate(response)
        guard let domain = positionVariableDomain, let v = positionVariable(of: response) else {
            return nil
        }
        return (domain.upper - v) / (domain.upper - domain.lower)
    }

    /// The configuration at a given `position`, starting from `current`: the
    /// inverse of `position(of:)`, for slider input. Keeps every other degree
    /// of freedom of `current` (advanced_ios radii; the proximity midpoint,
    /// moved toward 0 only when needed). Throws for categorical modalities,
    /// for a `position` outside [0, 1], and for an invalid `current`.
    public func moving(_ current: Response, toPosition position: Double) throws(InstrumentError) -> Response {
        try validate(current)
        try ClosedDomain(0, 1).validate(position, field: "position")
        guard let domain = positionVariableDomain else {
            throw .categorical(modality: id)
        }
        let v = domain.upper - position * (domain.upper - domain.lower)
        switch current {
        case .basicIOS, .overlap, .identification, .projection, .attribution:
            return Response.distance(DistanceResponse(d: v), for: id)!
        case .advancedIOS(let p):
            return .advancedIOS(AdvancedResponse(d: v, rSelf: p.rSelf, rOther: p.rOther))
        case .proximity(let p):
            return .proximity(try p.settingDistance(v))
        case .observation:
            return .observation(ObservationResponse(y: v))
        case .setMembership:
            throw .categorical(modality: id)
        }
    }

    private func positionVariable(of response: Response) -> Double? {
        switch response {
        case .basicIOS(let p), .overlap(let p), .identification(let p),
             .projection(let p), .attribution(let p):
            p.d
        case .advancedIOS(let p): p.d
        case .proximity(let p): p.d
        case .observation(let p): p.y
        case .setMembership: nil
        }
    }

    // MARK: Start rules (docs/DATA_DICTIONARY.md, "Context fields")

    /// `default_start`: position 0.5 (the domain midpoint, no pole as
    /// anchor); advanced_ios radii at 1; proximity centered; set_membership
    /// with both circles outside.
    public var defaultStart: Response {
        switch id {
        case .basicIOS, .overlap, .identification, .projection, .attribution:
            return Response.distance(DistanceResponse(d: positionVariableDomain!.midpoint), for: id)!
        case .advancedIOS:
            return .advancedIOS(AdvancedResponse(
                d: CanonicalGeometry.advancedDistance.midpoint,
                rSelf: CanonicalGeometry.baseRadius, rOther: CanonicalGeometry.baseRadius))
        case .proximity:
            let half = CanonicalGeometry.proximityDistance.midpoint / 2
            return .proximity(ProximityResponse(selfPosition: -half, otherPosition: half))
        case .observation:
            return .observation(ObservationResponse(y: CanonicalGeometry.observationY.midpoint))
        case .setMembership:
            return .setMembership(SetMembershipResponse(state: .neither))
        }
    }

    /// `random_start`: each variable uniform over its whole domain;
    /// advanced_ios draws d and both radii independently; proximity draws d
    /// with the circles centered; set_membership draws one of four states.
    public func randomStart(using generator: inout some RandomNumberGenerator) -> Response {
        func draw(_ domain: ClosedDomain) -> Double {
            Double.random(in: domain.lower...domain.upper, using: &generator)
        }
        switch id {
        case .basicIOS, .overlap, .identification, .projection, .attribution:
            return Response.distance(DistanceResponse(d: draw(positionVariableDomain!)), for: id)!
        case .advancedIOS:
            return .advancedIOS(AdvancedResponse(
                d: draw(CanonicalGeometry.advancedDistance),
                rSelf: draw(CanonicalGeometry.advancedRadius),
                rOther: draw(CanonicalGeometry.advancedRadius)))
        case .proximity:
            let half = draw(CanonicalGeometry.proximityDistance) / 2
            return .proximity(ProximityResponse(selfPosition: -half, otherPosition: half))
        case .observation:
            return .observation(ObservationResponse(y: draw(CanonicalGeometry.observationY)))
        case .setMembership:
            return .setMembership(SetMembershipResponse(
                state: SetMembershipState.allCases.randomElement(using: &generator)!))
        }
    }

    // MARK: Scene

    /// The canonical layout of a response, for renderers. Throws on invalid
    /// responses.
    public func scene(for response: Response) throws(InstrumentError) -> StimulusScene {
        try validate(response)
        let r0 = CanonicalGeometry.baseRadius
        func circle(_ role: CircleRole, _ x: Double, _ y: Double = 0, radius: Double = r0) -> PlacedCircle {
            PlacedCircle(role: role, center: CanonicalPoint(x: x, y: y), radius: radius)
        }
        let frame = CanonicalRect(
            centeredWidth: CanonicalGeometry.frameWidth, height: CanonicalGeometry.frameHeight)
        switch response {
        case .basicIOS(let p), .overlap(let p), .attribution(let p):
            return StimulusScene(circles: [circle(.selfCircle, -p.d / 2), circle(.otherCircle, p.d / 2)])
        case .advancedIOS(let p):
            return StimulusScene(circles: [
                circle(.selfCircle, -p.d / 2, radius: p.rSelf),
                circle(.otherCircle, p.d / 2, radius: p.rOther),
            ])
        case .identification(let p):
            let selfX = -CanonicalGeometry.stationaryOffset
            return StimulusScene(circles: [circle(.selfCircle, selfX), circle(.otherCircle, selfX + p.d)])
        case .projection(let p):
            let otherX = CanonicalGeometry.stationaryOffset
            return StimulusScene(circles: [circle(.otherCircle, otherX), circle(.selfCircle, otherX - p.d)])
        case .proximity(let p):
            return StimulusScene(circles: [circle(.selfCircle, p.selfPosition), circle(.otherCircle, p.otherPosition)])
        case .setMembership(let p):
            return StimulusScene(
                circles: [circle(.selfCircle, p.selfPosition), circle(.otherCircle, p.otherPosition)],
                frame: frame)
        case .observation(let p):
            return StimulusScene(
                circles: [
                    circle(.otherCircle, CanonicalGeometry.observationOtherX),
                    circle(.selfCircle, CanonicalGeometry.observationSelfX, p.y),
                ],
                frame: frame)
        }
    }

    /// The smallest rectangle containing every scene of the modality's whole
    /// domain. Renderers scale this rectangle uniformly to fit the window, so
    /// the domain is never cropped and `points_per_unit` is constant during a
    /// trial.
    public var bounds: CanonicalRect {
        let r0 = CanonicalGeometry.baseRadius
        let halfFrame = CanonicalRect(
            centeredWidth: CanonicalGeometry.frameWidth, height: CanonicalGeometry.frameHeight)
        switch id {
        case .basicIOS, .overlap, .attribution:
            let reach = positionVariableDomain!.upper / 2 + r0
            return CanonicalRect(minX: -reach, minY: -r0, maxX: reach, maxY: r0)
        case .identification, .projection:
            let reach = CanonicalGeometry.stationaryOffset + r0
            return CanonicalRect(minX: -reach, minY: -r0, maxX: reach, maxY: r0)
        case .advancedIOS:
            let rMax = CanonicalGeometry.advancedRadius.upper
            let reach = CanonicalGeometry.advancedDistance.upper / 2 + rMax
            return CanonicalRect(minX: -reach, minY: -rMax, maxX: reach, maxY: rMax)
        case .proximity:
            let reach = CanonicalGeometry.proximityAxis.upper + r0
            return CanonicalRect(minX: -reach, minY: -r0, maxX: reach, maxY: r0)
        case .setMembership:
            let reach = CanonicalGeometry.setOutsideOffset + r0
            return CanonicalRect(
                minX: -reach, minY: min(-r0, halfFrame.minY), maxX: reach, maxY: max(r0, halfFrame.maxY))
        case .observation:
            return CanonicalRect(
                minX: halfFrame.minX, minY: halfFrame.minY,
                maxX: halfFrame.maxX, maxY: CanonicalGeometry.observationY.upper + r0)
        }
    }
}
