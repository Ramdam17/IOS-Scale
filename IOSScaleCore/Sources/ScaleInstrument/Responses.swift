/// Center distance between two equal circles, in canonical units.
///
/// Used by basic_ios, overlap, identification, projection and attribution.
/// `r` is constant (1) and recorded so that every payload states its geometry
/// explicitly (stance 2).
public struct DistanceResponse: Codable, Sendable, Equatable {
    /// Center-to-center distance.
    public var d: Double
    /// Radius of both circles; always `CanonicalGeometry.baseRadius`.
    public var r: Double

    public init(d: Double, r: Double = CanonicalGeometry.baseRadius) {
        self.d = d
        self.r = r
    }
}

/// advanced_ios: center distance and both radii, all participant-controlled.
///
/// The radii are response variables, never context (stance 2).
public struct AdvancedResponse: Codable, Sendable, Equatable {
    public var d: Double
    public var rSelf: Double
    public var rOther: Double

    public init(d: Double, rSelf: Double, rOther: Double) {
        self.d = d
        self.rSelf = rSelf
        self.rOther = rOther
    }

    enum CodingKeys: String, CodingKey {
        case d
        case rSelf = "r_self"
        case rOther = "r_other"
    }
}

/// Set Membership category. The category is the datum; no continuous score
/// is derived from it.
public enum SetMembershipState: String, Codable, CaseIterable, Sendable {
    case neither
    case selfOnly = "self_only"
    case otherOnly = "other_only"
    case both

    /// Whether Self is inside the set.
    public var selfInside: Bool { self == .selfOnly || self == .both }
    /// Whether Other is inside the set.
    public var otherInside: Bool { self == .otherOnly || self == .both }

    /// The state for a given pair of memberships.
    public init(selfInside: Bool, otherInside: Bool) {
        switch (selfInside, otherInside) {
        case (false, false): self = .neither
        case (true, false): self = .selfOnly
        case (false, true): self = .otherOnly
        case (true, true): self = .both
        }
    }
}

/// set_membership: the category plus the displayed slot positions (x of each
/// center). The positions are determined by the state and validated against
/// it.
public struct SetMembershipResponse: Codable, Sendable, Equatable {
    public var state: SetMembershipState
    public var selfPosition: Double
    public var otherPosition: Double

    /// Builds the response with the canonical slot positions of `state`.
    public init(state: SetMembershipState) {
        self.state = state
        let slots = SetMembershipResponse.slots(for: state)
        self.selfPosition = slots.selfX
        self.otherPosition = slots.otherX
    }

    /// Builds a response with explicit positions, as read from storage. Use
    /// `ModalityConfig.validate` to check them against the state.
    public init(state: SetMembershipState, selfPosition: Double, otherPosition: Double) {
        self.state = state
        self.selfPosition = selfPosition
        self.otherPosition = otherPosition
    }

    /// Canonical snap slots: both inside at ∓1.25, alone inside at 0,
    /// outside at ∓4.25 (Self always on the left).
    public static func slots(for state: SetMembershipState) -> (selfX: Double, otherX: Double) {
        let inside = CanonicalGeometry.setBothInsideOffset
        let outside = CanonicalGeometry.setOutsideOffset
        switch state {
        case .neither: return (-outside, outside)
        case .selfOnly: return (0, outside)
        case .otherOnly: return (-outside, 0)
        case .both: return (-inside, inside)
        }
    }

    enum CodingKeys: String, CodingKey {
        case state
        case selfPosition = "self_position"
        case otherPosition = "other_position"
    }
}

/// proximity: x of each circle center on the horizontal axis.
public struct ProximityResponse: Codable, Sendable, Equatable {
    public var selfPosition: Double
    public var otherPosition: Double

    public init(selfPosition: Double, otherPosition: Double) {
        self.selfPosition = selfPosition
        self.otherPosition = otherPosition
    }

    /// Center distance (Other is always on the right of Self).
    public var d: Double { otherPosition - selfPosition }

    /// Midpoint between the two centers.
    public var midpoint: Double { (selfPosition + otherPosition) / 2 }

    /// The configuration at center distance `d` around the current midpoint.
    ///
    /// When a center would leave the axis, the midpoint moves toward 0 just
    /// enough to keep both centers on it. The result is what is displayed and
    /// recorded, so the path dependence of the midpoint never reaches the
    /// data unseen. `d` must lie in the proximity distance domain.
    public func settingDistance(_ d: Double) throws(InstrumentError) -> ProximityResponse {
        try CanonicalGeometry.proximityDistance.validate(d, field: "d")
        let axis = CanonicalGeometry.proximityAxis
        let half = d / 2
        let mid = min(max(midpoint, axis.lower + half), axis.upper - half)
        return ProximityResponse(selfPosition: mid - half, otherPosition: mid + half)
    }

    enum CodingKeys: String, CodingKey {
        case selfPosition = "self_position"
        case otherPosition = "other_position"
    }
}

/// observation: vertical distance of Self's center below the scene frame's
/// horizontal midline.
public struct ObservationResponse: Codable, Sendable, Equatable {
    public var y: Double

    public init(y: Double) {
        self.y = y
    }
}

/// The configuration a participant produced, typed per modality.
///
/// Encoded as a flat object that carries its modality, e.g.
/// `{"modality": "advanced_ios", "d": 1.83, "r_self": 1.4, "r_other": 0.6}`,
/// so that both responses and start responses decode on their own.
public enum Response: Sendable, Equatable {
    case basicIOS(DistanceResponse)
    case advancedIOS(AdvancedResponse)
    case overlap(DistanceResponse)
    case setMembership(SetMembershipResponse)
    case proximity(ProximityResponse)
    case identification(DistanceResponse)
    case projection(DistanceResponse)
    case attribution(DistanceResponse)
    case observation(ObservationResponse)

    /// The modality this response belongs to.
    public var modality: ModalityID {
        switch self {
        case .basicIOS: .basicIOS
        case .advancedIOS: .advancedIOS
        case .overlap: .overlap
        case .setMembership: .setMembership
        case .proximity: .proximity
        case .identification: .identification
        case .projection: .projection
        case .attribution: .attribution
        case .observation: .observation
        }
    }

    /// The equal-circle distance payload, for the modalities that use one.
    public var distance: DistanceResponse? {
        switch self {
        case .basicIOS(let p), .overlap(let p), .identification(let p),
             .projection(let p), .attribution(let p):
            p
        default:
            nil
        }
    }

    /// Wraps an equal-circle distance payload in the given modality's case.
    /// Returns nil for modalities whose payload is not a `DistanceResponse`.
    public static func distance(_ payload: DistanceResponse, for modality: ModalityID) -> Response? {
        switch modality {
        case .basicIOS: .basicIOS(payload)
        case .overlap: .overlap(payload)
        case .identification: .identification(payload)
        case .projection: .projection(payload)
        case .attribution: .attribution(payload)
        case .advancedIOS, .setMembership, .proximity, .observation: nil
        }
    }
}

extension Response: Codable {
    private enum ModalityKey: String, CodingKey {
        case modality
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: ModalityKey.self)
        let modality = try container.decode(ModalityID.self, forKey: .modality)
        switch modality {
        case .basicIOS: self = .basicIOS(try DistanceResponse(from: decoder))
        case .advancedIOS: self = .advancedIOS(try AdvancedResponse(from: decoder))
        case .overlap: self = .overlap(try DistanceResponse(from: decoder))
        case .setMembership: self = .setMembership(try SetMembershipResponse(from: decoder))
        case .proximity: self = .proximity(try ProximityResponse(from: decoder))
        case .identification: self = .identification(try DistanceResponse(from: decoder))
        case .projection: self = .projection(try DistanceResponse(from: decoder))
        case .attribution: self = .attribution(try DistanceResponse(from: decoder))
        case .observation: self = .observation(try ObservationResponse(from: decoder))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: ModalityKey.self)
        try container.encode(modality, forKey: .modality)
        switch self {
        case .basicIOS(let p), .overlap(let p), .identification(let p),
             .projection(let p), .attribution(let p):
            try p.encode(to: encoder)
        case .advancedIOS(let p): try p.encode(to: encoder)
        case .setMembership(let p): try p.encode(to: encoder)
        case .proximity(let p): try p.encode(to: encoder)
        case .observation(let p): try p.encode(to: encoder)
        }
    }
}
