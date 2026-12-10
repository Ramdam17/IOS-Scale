import Testing
@testable import ScaleInstrument

/// The version numbers must match the targets declared in
/// docs/DATA_DICTIONARY.md; changing one here without the dictionary breaks
/// AGENTS.md invariants 3 and 4.
@Test func versionsMatchDataDictionaryTargets() {
    #expect(InstrumentVersions.schema == 2)
    #expect(InstrumentVersions.instrument == 1)
}
