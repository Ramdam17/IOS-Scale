/// A violation of the instrument's domain or encoding rules.
///
/// Stance 2: out-of-domain values are loud errors, never silent clamps. Every
/// case names the offending field with its serialized (snake_case) name so
/// that the error is actionable in logs.
public enum InstrumentError: Error, Equatable, Sendable {
    /// A value lies outside its closed domain `[lower, upper]`.
    case outOfDomain(field: String, value: Double, lower: Double, upper: Double)
    /// A value is NaN or infinite.
    case nonFinite(field: String)
    /// A constant payload field (e.g. `r` = 1) holds another value.
    case notConstant(field: String, value: Double, expected: Double)
    /// Set Membership positions disagree with the recorded state.
    case inconsistentSetMembership(state: SetMembershipState, selfPosition: Double, otherPosition: Double)
    /// A position operation was requested on a categorical modality.
    case categorical(modality: ModalityID)
    /// A response belongs to another modality than the one expected.
    case modalityMismatch(expected: ModalityID, found: ModalityID)
}

/// A closed interval of admissible values for one canonical quantity.
public struct ClosedDomain: Sendable, Equatable {
    public let lower: Double
    public let upper: Double

    public init(_ lower: Double, _ upper: Double) {
        precondition(lower < upper, "empty domain")
        self.lower = lower
        self.upper = upper
    }

    /// Midpoint of the domain.
    public var midpoint: Double { (lower + upper) / 2 }

    /// Throws unless `value` is finite and within `[lower, upper]`.
    public func validate(_ value: Double, field: String) throws(InstrumentError) {
        guard value.isFinite else { throw .nonFinite(field: field) }
        guard value >= lower, value <= upper else {
            throw .outOfDomain(field: field, value: value, lower: lower, upper: upper)
        }
    }
}
