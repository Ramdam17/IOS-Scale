import Foundation
import Testing
@testable import ScaleInstrument

/// The source catalog, read from the package tree so that the tests see what
/// a translator edits, independently of how the build compiles it.
private func sourceCatalog() throws -> [String: [String: String]] {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources/ScaleInstrument/Resources/Modalities.xcstrings")
    let root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let strings = try #require(root["strings"] as? [String: Any])
    var result: [String: [String: String]] = [:]
    for (key, entry) in strings {
        let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
        var values: [String: String] = [:]
        for (language, unit) in localizations {
            let stringUnit = (unit as? [String: Any])?["stringUnit"] as? [String: Any]
            if stringUnit?["state"] as? String == "translated", let value = stringUnit?["value"] as? String {
                values[language] = value
            }
        }
        result[key] = values
    }
    return result
}

private func resolve(_ resource: LocalizedStringResource, _ language: String) -> String {
    var resource = resource
    resource.locale = Locale(identifier: language)
    return String(localized: resource)
}

private let languages = ["en", "fr"]

@Suite("Modality documentation")
struct ModalityDocumentationTests {
    @Test("Every key the code uses is in the catalog, translated in EN and FR, and no key is unused")
    func catalogMatchesCode() throws {
        let catalog = try sourceCatalog()
        let used = Set(ModalityID.allCases.flatMap { id in id.documentation.fields.map(id.documentation.key) })
        #expect(Set(catalog.keys) == used)
        for key in used {
            for language in languages {
                let value = catalog[key]?[language] ?? ""
                #expect(!value.trimmingCharacters(in: .whitespaces).isEmpty, "\(key) [\(language)]")
            }
        }
    }

    @Test("Each text resolves from the built bundle in both languages", arguments: ModalityID.allCases)
    func resolvesFromBundle(_ id: ModalityID) throws {
        let doc = id.documentation
        let catalog = try sourceCatalog()
        let resources = [doc.title, doc.measures, doc.method, doc.instruction] + doc.endDescriptions
        for (field, resource) in zip(doc.fields, resources) {
            for language in languages {
                #expect(resolve(resource, language) == catalog[doc.key(field)]?[language], "\(field) [\(language)]")
            }
        }
    }

    @Test("Continuous modalities describe two ends; Set Membership describes its four states")
    func endCounts() {
        for id in ModalityID.allCases {
            let expected = id == .setMembership ? SetMembershipState.allCases.count : 2
            #expect(id.documentation.endDescriptions.count == expected, "\(id)")
        }
    }

    @Test("Apart from the names, every French text differs from its English text")
    func frenchIsTranslated() throws {
        let catalog = try sourceCatalog()
        for (key, values) in catalog where !key.hasSuffix(".title") {
            #expect(values["en"] != values["fr"], "\(key)")
        }
    }

    /// Stance 4: the texts name the geometry, the gesture and the judgment,
    /// never the construct as a quantity to increase, and never a score.
    /// The list holds the words the stances and the v1 audit flagged. The
    /// modality names are exempt: "Proximity" is a name, not a description.
    @Test("No text outside the names uses a flagged word")
    func noFlaggedWords() throws {
        let flagged = [
            "close", "connect", "merge", "intima", "bond", "score", "percent", "%",
            "proche", "proximit", "rapproch", "connect", "lien", "fusion", "intimit", "pourcent",
        ]
        let catalog = try sourceCatalog()
        for (key, values) in catalog where !key.hasSuffix(".title") {
            for (language, value) in values {
                let lowered = value.lowercased()
                for word in flagged {
                    #expect(!lowered.contains(word), "\(key) [\(language)] contains \"\(word)\"")
                }
            }
        }
    }

    /// The advanced_ios method states the radius domain in words. If the
    /// constant changes, this test fails until the text is updated and
    /// `instrument_version` is bumped.
    @Test("The advanced_ios method text states the current radius domain")
    func advancedRadiusTextMatchesConstant() throws {
        let catalog = try sourceCatalog()
        let key = ModalityID.advancedIOS.documentation.key("method")
        let domain = CanonicalGeometry.advancedRadius
        #expect(domain == ClosedDomain(0.2, 2.0), "update \(key) and bump instrument_version")
        #expect(catalog[key]?["en"]?.contains("from 0.2 to 2 times") == true)
        #expect(catalog[key]?["fr"]?.contains("de 0,2 à 2 fois") == true)
    }

    /// Stance 1 heuristic: the two ends of a continuum get descriptions of
    /// comparable length, so that neither is richer than the other. Length is
    /// a proxy, not a measure of richness; the stance review reads the texts.
    @Test("The two end descriptions of a continuum have comparable lengths")
    func endsAreBalanced() throws {
        let catalog = try sourceCatalog()
        for id in ModalityID.allCases where id != .setMembership {
            let doc = id.documentation
            for language in languages {
                let lengths = doc.endFields.map { Double(catalog[doc.key($0)]?[language]?.count ?? 0) }
                let ratio = lengths.max()! / lengths.min()!
                #expect(ratio <= 1.6, "\(id) [\(language)] ratio \(ratio)")
            }
        }
    }
}
