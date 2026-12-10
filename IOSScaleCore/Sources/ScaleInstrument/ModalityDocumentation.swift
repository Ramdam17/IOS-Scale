import Foundation

/// The participant- and researcher-facing documentation of a modality, in
/// English and French: its name, what it measures, how it is manipulated, a
/// suggested instruction, and a neutral description of each end of its
/// domain.
///
/// These texts are part of the instrument: changing one bumps
/// `instrument_version` once the data dictionary leaves draft (stance 5).
/// They follow stance 4: the descriptions name the geometry, and the
/// instruction names the manipulation and the judgment asked, never a
/// preferred region.
///
/// The strings live in the `Modalities` string catalog of this module, under
/// keys of the form `modality.<id>.<field>`.
public struct ModalityDocumentation: Sendable {
    public let modality: ModalityID

    public init(_ modality: ModalityID) {
        self.modality = modality
    }

    /// The modality's display name.
    public var title: LocalizedStringResource { resource("title") }
    /// What the modality measures.
    public var measures: LocalizedStringResource { resource("measures") }
    /// How the stimulus is manipulated.
    public var method: LocalizedStringResource { resource("method") }
    /// The suggested instruction to the participant.
    public var instruction: LocalizedStringResource { resource("instruction") }

    /// The ends of the response domain, each described by its geometry. For a
    /// continuous modality: the configuration at `position` 0, then at 1. For
    /// `set_membership`: one description per state, in
    /// `SetMembershipState.allCases` order.
    public var endDescriptions: [LocalizedStringResource] {
        endFields.map(resource)
    }

    /// The catalog fields behind `endDescriptions`.
    var endFields: [String] {
        if modality == .setMembership {
            SetMembershipState.allCases.map { "state.\($0.rawValue)" }
        } else {
            ["pole.0", "pole.1"]
        }
    }

    /// Every catalog field this modality uses.
    var fields: [String] {
        ["title", "measures", "method", "instruction"] + endFields
    }

    func key(_ field: String) -> String {
        "modality.\(modality.rawValue).\(field)"
    }

    func resource(_ field: String) -> LocalizedStringResource {
        LocalizedStringResource(
            String.LocalizationValue(key(field)),
            table: Self.table,
            bundle: .atURL(Bundle.module.bundleURL)
        )
    }

    static let table = "Modalities"
}

extension ModalityID {
    /// This modality's documentation.
    public var documentation: ModalityDocumentation { ModalityDocumentation(self) }
}
