/// Identity of a measurement modality.
///
/// The raw value is the serialized name used in storage and exports
/// (`docs/DATA_DICTIONARY.md`); changing one is a schema change.
public enum ModalityID: String, Codable, CaseIterable, Sendable, Hashable {
    case basicIOS = "basic_ios"
    case advancedIOS = "advanced_ios"
    case overlap
    case setMembership = "set_membership"
    case proximity
    case identification
    case projection
    case attribution
    case observation
}
