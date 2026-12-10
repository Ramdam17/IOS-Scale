/// Version numbers stamped on every measurement.
///
/// `schema` versions the export columns and payload fields; `instrument`
/// versions the geometry constants and modality documentation. Positions are
/// only comparable at equal `instrument` version. Both are defined in
/// `docs/DATA_DICTIONARY.md`, which must be updated in the same change as any
/// bump (AGENTS.md invariants 3 and 4).
public enum InstrumentVersions {
    /// Version of the recorded fields and export columns.
    public static let schema = 2
    /// Version of the canonical geometry constants and modality documentation.
    public static let instrument = 1
}
