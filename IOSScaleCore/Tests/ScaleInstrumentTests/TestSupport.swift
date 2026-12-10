@testable import ScaleInstrument

/// Deterministic generator (SplitMix64) so property tests are reproducible.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The continuous modalities whose payload is a `DistanceResponse`.
let equalDistanceModalities: [ModalityID] = [.basicIOS, .overlap, .identification, .projection, .attribution]

/// `count + 1` evenly spaced values over a domain, endpoints included.
func samples(_ domain: ClosedDomain, count: Int = 40) -> [Double] {
    (0...count).map { domain.lower + (domain.upper - domain.lower) * Double($0) / Double(count) }
}

/// A response of the given continuous modality whose position variable is `v`
/// (advanced_ios radii at 1, proximity centered).
func response(_ modality: ModalityID, variable v: Double) -> Response {
    switch modality {
    case .advancedIOS: .advancedIOS(AdvancedResponse(d: v, rSelf: 1, rOther: 1))
    case .proximity: .proximity(ProximityResponse(selfPosition: -v / 2, otherPosition: v / 2))
    case .observation: .observation(ObservationResponse(y: v))
    case .setMembership: .setMembership(SetMembershipResponse(state: .neither))
    default: Response.distance(DistanceResponse(d: v), for: modality)!
    }
}
