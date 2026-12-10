/// Constants of the canonical instrument space (instrument_version 1).
///
/// All lengths are in canonical units: the base circle radius r₀ is 1. The
/// screen only applies a uniform scale (`points_per_unit`), so these values
/// define the stimulus identically on every device (stance 5). Every value
/// here is documented in `docs/DATA_DICTIONARY.md`; changing one requires an
/// `instrument_version` bump once a version has shipped.
///
/// The bounds are heuristic design choices, not literature values: 4 places
/// equal-circle tangency at position 0.5, so separated and overlapping
/// configurations each occupy half of the continuum.
public enum CanonicalGeometry {
    /// Base circle radius r₀.
    public static let baseRadius = 1.0

    /// Center distance domain of the equal-circle distance modalities
    /// (basic_ios, identification, projection, attribution).
    public static let distance = ClosedDomain(0, 4)

    /// Center distance domain of advanced_ios: the worst case of two radii at
    /// 2.0 (sum 4) plus margin, so full separation is always reachable.
    public static let advancedDistance = ClosedDomain(0, 5)

    /// Radius domain of each advanced_ios circle.
    public static let advancedRadius = ClosedDomain(0.2, 2.0)

    /// Center distance domain of overlap: tangent (2) to concentric (0).
    public static let overlapDistance = ClosedDomain(0, 2)

    /// Domain of each proximity circle center on the horizontal axis.
    public static let proximityAxis = ClosedDomain(-4, 4)

    /// Domain of the proximity center distance: contact (2) to maximal
    /// separation (8). Circles never overlap.
    public static let proximityDistance = ClosedDomain(2, 8)

    /// Stationary circle offset in identification and projection: the
    /// stationary circle sits at ∓2 and the mover starts at ±2.
    public static let stationaryOffset = 2.0

    /// Width and height of the Set Membership set rectangle and of the
    /// Observation scene frame, both centered at the origin.
    public static let frameWidth = 5.5
    public static let frameHeight = 3.0

    /// Set Membership snap slots on the frame's horizontal midline.
    public static let setBothInsideOffset = 1.25
    public static let setOutsideOffset = 4.25

    /// Observation: Other's fixed x inside the scene, Self's travel line x,
    /// and Self's vertical distance domain below the frame's midline.
    public static let observationOtherX = 1.25
    public static let observationSelfX = -1.25
    public static let observationY = ClosedDomain(0, 4.5)
}
