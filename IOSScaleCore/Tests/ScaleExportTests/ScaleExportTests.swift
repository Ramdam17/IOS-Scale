// Tests for ScaleExport: golden files, column contract, escaping, ordering,
// trash exclusion, filenames, JSON fidelity.
import Foundation
import ScaleInstrument
import ScaleStore
import Testing
@testable import ScaleExport

// MARK: Fixture

func uuid(_ n: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
}

/// Reads a fixture timestamp the way the export reads one, so that fixtures
/// sit on the same millisecond grid as decoded files.
func utc(_ s: String) -> Date {
    try! ExportDate.decode(s, codingPath: [])
}

/// The seven boolean context fields take values from three variants. Each
/// field has a distinct 3-bit code (1 to 7) and variant k takes bit k, so any
/// two boolean columns differ in at least one variant: a swap of two columns
/// cannot go unnoticed.
func flags(_ variant: Int) -> [Bool] {
    (1...7).map { code in (code >> variant) & 1 == 1 }
}

func measurement(
    _ id: Int, at time: String, _ response: Response, start: Response? = nil,
    rule: ResetBehavior = .defaultStart, durationMs: Int = 4_250, variant: Int = 0
) -> MeasurementSnapshot {
    let config = ModalityConfig.of(response.modality)
    let f = flags(variant)
    let rendering = RenderingConditions(
        colorScheme: .light, deviceModel: "iPad16,3", windowWidthPt: 1032, windowHeightPt: 1376,
        pointsPerUnit: 60, increaseContrast: f[3], reduceTransparency: f[4],
        dynamicTypeSize: .xLarge, boldText: f[5], invertColors: f[6])
    let context = MeasurementContext(
        style: .classic, feedback: FeedbackOptions(showsValue: f[0], showsLabels: f[1], celebrations: f[2]),
        language: "fr", startResponse: start ?? config.defaultStart, resetBehavior: rule,
        durationMs: durationMs, rendering: rendering, appVersion: "2.0.0")
    return MeasurementSnapshot(
        id: uuid(id), timestamp: utc(time), response: response,
        position: try! config.position(of: response), context: context)
}

/// Three sessions, given out of order. The guest session was created first;
/// the third session is in the trash.
let fixture: [SessionSnapshot] = [
    SessionSnapshot(
        id: uuid(1), createdAt: utc("2027-01-15T08:30:00.000Z"), participantCode: "P07",
        deviceName: "iPad", deviceCustomId: "iPad-Labo-2",
        notes: "Calm, then \"tired\"\nsecond line", deletedAt: nil,
        measurements: [
            // Inserted after the basic_ios measurement it follows in time.
            measurement(12, at: "2027-01-15T08:30:10.000Z", .setMembership(SetMembershipResponse(state: .both)),
                        variant: 1),
            measurement(11, at: "2027-01-15T08:30:05.250Z", .basicIOS(DistanceResponse(d: 1))),
            measurement(
                13, at: "2027-01-15T08:30:20.125Z",
                .advancedIOS(AdvancedResponse(d: 2.5, rSelf: 0.7, rOther: 1.3)),
                start: .advancedIOS(AdvancedResponse(d: 4.2, rSelf: 1.9, rOther: 0.25)), rule: .randomStart,
                variant: 2),
        ]),
    SessionSnapshot(
        id: uuid(3), createdAt: utc("2027-01-15T07:00:00.000Z"), participantCode: "P01",
        deviceName: "iPad", deviceCustomId: nil, notes: "", deletedAt: utc("2027-01-16T10:00:00.000Z"),
        measurements: [measurement(31, at: "2027-01-15T07:00:03.000Z", .basicIOS(DistanceResponse(d: 3)))]),
    SessionSnapshot(
        id: uuid(2), createdAt: utc("2027-01-15T08:00:00.000Z"), participantCode: nil,
        deviceName: "iPad", deviceCustomId: nil, notes: "tab\there", deletedAt: nil,
        measurements: [
            measurement(21, at: "2027-01-15T08:00:07.000Z",
                        .proximity(ProximityResponse(selfPosition: -1.5, otherPosition: 3.5)), durationMs: 812,
                        variant: 1),
            measurement(22, at: "2027-01-15T08:00:15.500Z", .observation(ObservationResponse(y: 0.1)),
                        rule: .keepPosition, variant: 2),
        ]),
]

func text(_ format: ExportFormat, _ sessions: [SessionSnapshot] = fixture) throws -> String {
    String(decoding: try Exporter.data(for: sessions, format: format), as: UTF8.self)
}

func golden(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Golden"))
    return try String(contentsOf: url, encoding: .utf8)
}

/// Minimal RFC 4180 reader, written independently of the exporter, to check
/// what a spreadsheet or pandas would read back.
func parse(_ text: String, separator: Character) -> [[String]] {
    var records: [[String]] = []
    var record: [String] = []
    var field = ""
    var quoted = false
    var chars = Array(text)
    var i = 0
    while i < chars.count {
        let c = chars[i]
        if quoted {
            if c == "\"" {
                if i + 1 < chars.count, chars[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
            } else {
                field.append(c)
            }
        } else if c == "\"" {
            quoted = true
        } else if c == separator {
            record.append(field); field = ""
        } else if c == "\r\n" || c == "\n" {
            record.append(field); field = ""
            records.append(record); record = []
        } else {
            field.append(c)
        }
        i += 1
    }
    chars.removeAll()
    return records
}

// MARK: Golden files

@Suite("Golden files")
struct GoldenTests {
    /// Set `RECORD_GOLDEN=<dir>` to write the current output for review.
    func recordIfAsked() throws {
        guard let dir = ProcessInfo.processInfo.environment["RECORD_GOLDEN"] else { return }
        for format in ExportFormat.allCases {
            let url = URL(filePath: dir).appending(path: "export.\(format.fileExtension)")
            try Exporter.data(for: fixture, format: format).write(to: url)
        }
    }

    @Test("Each format matches its reviewed golden file byte for byte", arguments: ExportFormat.allCases)
    func matchesGolden(format: ExportFormat) throws {
        try recordIfAsked()
        #expect(try text(format) == golden("export.\(format.fileExtension)"))
    }
}

// MARK: Column contract

@Suite("Columns")
struct ColumnTests {
    /// The list in `docs/DATA_DICTIONARY.md`, copied by hand.
    static let dictionaryColumns = [
        "session_id", "session_created_at", "participant_code", "device_name", "device_custom_id", "session_notes",
        "measurement_id", "timestamp", "modality", "position",
        "basic_ios_d", "basic_ios_r", "advanced_ios_d", "advanced_ios_r_self", "advanced_ios_r_other",
        "overlap_d", "overlap_r", "set_membership_state", "set_membership_self_position",
        "set_membership_other_position", "proximity_self_position", "proximity_other_position",
        "identification_d", "identification_r", "projection_d", "projection_r", "attribution_d", "attribution_r",
        "observation_y",
        "start_basic_ios_d", "start_basic_ios_r", "start_advanced_ios_d", "start_advanced_ios_r_self",
        "start_advanced_ios_r_other", "start_overlap_d", "start_overlap_r", "start_set_membership_state",
        "start_set_membership_self_position", "start_set_membership_other_position",
        "start_proximity_self_position", "start_proximity_other_position", "start_identification_d",
        "start_identification_r", "start_projection_d", "start_projection_r", "start_attribution_d",
        "start_attribution_r", "start_observation_y",
        "style", "color_scheme", "shows_value", "shows_labels", "celebrations", "language", "reset_behavior",
        "duration_ms", "device_model", "orientation", "window_width_pt", "window_height_pt", "points_per_unit",
        "increase_contrast", "reduce_transparency", "dynamic_type_size", "bold_text", "invert_colors",
        "app_version", "schema_version", "instrument_version",
    ]

    @Test("The header is the dictionary's 69 columns, in order")
    func header() {
        #expect(Exporter.columns.count == 69)
        #expect(Exporter.columns == Self.dictionaryColumns)
    }

    @Test("Payload columns match the JSON payload keys of every modality", arguments: ModalityID.allCases)
    func payloadKeysMatchJSON(modality: ModalityID) throws {
        let response = ModalityConfig.of(modality).defaultStart
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(response)) as! [String: Any]
        let keys = Set(object.keys).subtracting(["modality"])
        #expect(Set(Exporter.payloadFields(of: modality)) == keys)
    }

    @Test("Every record has 69 fields, in CSV and TSV", arguments: [ExportFormat.csv, .tsv])
    func fieldCount(format: ExportFormat) throws {
        let records = parse(try text(format), separator: format == .csv ? "," : "\t")
        #expect(records.count == 1 + 5, "header + the five measurements outside the trash")
        for record in records { #expect(record.count == 69) }
    }

    @Test("Each context and payload cell equals the JSON value of its column")
    func cellsMatchJSON() throws {
        let records = parse(try text(.csv), separator: ",")
        let header = records[0]
        let document = try JSONSerialization.jsonObject(with: Exporter.data(for: fixture, format: .json)) as! [String: Any]
        let measurements = (document["sessions"] as! [[String: Any]]).flatMap { $0["measurements"] as! [[String: Any]] }
        #expect(measurements.count == records.count - 1)
        for (record, m) in zip(records.dropFirst(), measurements) {
            let row = Dictionary(uniqueKeysWithValues: zip(header, record))
            var expected: [String: Any] = [:]
            for (key, value) in m["context"] as! [String: Any] where key != "start_response" { expected[key] = value }
            let modality = m["modality"] as! String
            for (key, value) in m["response"] as! [String: Any] where key != "modality" {
                expected["\(modality)_\(key)"] = value
            }
            for (key, value) in (m["context"] as! [String: Any])["start_response"] as! [String: Any] where key != "modality" {
                expected["start_\(modality)_\(key)"] = value
            }
            #expect(expected.count == 21 + 2 * Exporter.payloadFields(of: ModalityID(rawValue: modality)!).count)
            for (column, value) in expected {
                let cell = try #require(row[column], "missing column \(column)")
                if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
                    #expect(cell == (number.boolValue ? "true" : "false"), "\(column)")
                } else if let number = value as? NSNumber {
                    #expect(Double(cell) == number.doubleValue, "\(column)")
                } else {
                    #expect(cell == value as? String, "\(column)")
                }
            }
        }
    }

    @Test("Only the measured modality's payload columns are filled")
    func onlyOwnPayload() throws {
        let records = parse(try text(.csv), separator: ",")
        let header = records[0]
        for record in records.dropFirst() {
            let row = Dictionary(uniqueKeysWithValues: zip(header, record))
            let modality = try #require(row["modality"])
            for column in Exporter.payloadColumns {
                let own = column.hasPrefix(modality + "_")
                #expect(row[column]!.isEmpty == !own, "\(column) for \(modality)")
                #expect(row["start_" + column]!.isEmpty == !own, "start_\(column) for \(modality)")
            }
        }
    }
}

// MARK: Content

@Suite("Content")
struct ContentTests {
    @Test("Trashed sessions are excluded from every format", arguments: ExportFormat.allCases)
    func trashExcluded(format: ExportFormat) throws {
        let out = try text(format)
        #expect(!out.contains(uuid(3).uuidString))
        #expect(!out.contains(uuid(31).uuidString))
        #expect(out.contains(uuid(1).uuidString))
    }

    @Test("Rows follow session creation, then measurement timestamp")
    func rowOrder() throws {
        let records = parse(try text(.csv), separator: ",")
        #expect(records.dropFirst().map { $0[6] } == [21, 22, 11, 12, 13].map { uuid($0).uuidString })
    }

    @Test("The output does not depend on the input order", arguments: ExportFormat.allCases)
    func deterministic(format: ExportFormat) throws {
        let shuffled = fixture.reversed().map { s in
            var s = s; s.measurements.reverse(); return s
        }
        #expect(try text(format, Array(shuffled)) == text(format))
    }

    @Test("Separators, quotes and line breaks in notes read back exactly", arguments: [ExportFormat.csv, .tsv])
    func escapingRoundTrip(format: ExportFormat) throws {
        let records = parse(try text(format), separator: format == .csv ? "," : "\t")
        let notes = Set(records.dropFirst().map { $0[5] })
        #expect(notes == ["Calm, then \"tired\"\nsecond line", "tab\there"])
    }

    @Test("A field is quoted only when it must be")
    func minimalQuoting() {
        #expect(Exporter.escape("plain", separator: ",") == "plain")
        #expect(Exporter.escape("a,b", separator: ",") == "\"a,b\"")
        #expect(Exporter.escape("a,b", separator: "\t") == "a,b")
        #expect(Exporter.escape("a\tb", separator: "\t") == "\"a\tb\"")
        #expect(Exporter.escape("say \"hi\"", separator: ",") == "\"say \"\"hi\"\"\"")
        #expect(Exporter.escape("l1\r\nl2", separator: ",") == "\"l1\r\nl2\"")
        #expect(Exporter.escape("l1\rl2", separator: ",") == "\"l1\rl2\"")
    }

    @Test("Numbers are the shortest round-trip decimal, with a dot")
    func numbers() {
        #expect(Exporter.number(0.1) == "0.1")
        #expect(Exporter.number(2) == "2.0")
        #expect(Exporter.number(1.0 / 3.0) == "0.3333333333333333")
        #expect(Double(Exporter.number(1.0 / 3.0)) == 1.0 / 3.0)
        #expect(Exporter.number(-1.25) == "-1.25")
    }

    @Test("Under a French locale, numbers still use a dot and dates stay UTC")
    func frenchLocale() throws {
        // The formatters take no locale; comparing against a French
        // NumberFormatter shows the difference they would make.
        let fr = NumberFormatter()
        fr.locale = Locale(identifier: "fr_FR")
        fr.maximumFractionDigits = 3
        #expect(fr.string(from: 0.75) == "0,75")
        let records = parse(try text(.csv), separator: ",")
        let header = records[0]
        let row = Dictionary(uniqueKeysWithValues: zip(header, records[3]))
        #expect(row["position"] == "0.75")
        #expect(row["timestamp"] == "2027-01-15T08:30:05.250Z")
    }
}

// MARK: Filenames

@Suite("Filenames")
struct FilenameTests {
    let date = utc("2027-01-15T08:30:00.000Z")

    @Test("Participant scope, date and extension")
    func participant() {
        #expect(Exporter.filename(participantCode: "P07", date: date, format: .csv, timeZone: .gmt)
            == "ios-scale_P07_2027-01-15_083000.csv")
    }

    @Test("No participant gives the 'all' scope", arguments: [nil, "", "  "] as [String?])
    func all(code: String?) {
        #expect(Exporter.filename(participantCode: code, date: date, format: .json, timeZone: .gmt)
            == "ios-scale_all_2027-01-15_083000.json")
    }

    @Test("Unsafe characters in the code become dashes; letters are kept")
    func sanitized() {
        #expect(Exporter.filename(participantCode: "P 07/é:x", date: date, format: .tsv, timeZone: .gmt)
            == "ios-scale_P-07-é-x_2027-01-15_083000.tsv")
    }

    @Test("The date is written in the given time zone")
    func timeZone() {
        let montreal = TimeZone(identifier: "America/Montreal")!
        #expect(Exporter.filename(participantCode: nil, date: date, format: .csv, timeZone: montreal)
            == "ios-scale_all_2027-01-15_033000.csv")
    }
}

// MARK: Timestamps

@Suite("Timestamps")
struct TimestampTests {
    @Test(
        "A written timestamp reads back and prints as itself",
        arguments: [
            "2027-01-15T08:30:00.000Z", "2027-01-15T08:30:00.001Z", "2027-01-15T08:30:00.002Z",
            "2027-01-15T08:30:00.999Z", "2027-12-31T23:59:59.999Z", "2027-01-15T08:30:05.250Z",
            "1969-12-31T23:59:59.999Z", "2001-01-01T00:00:00.001Z",
        ])
    func stringRoundTrip(_ text: String) throws {
        #expect(ExportDate.string(try ExportDate.decode(text, codingPath: [])) == text)
    }

    @Test("Any instant prints as its truncated millisecond, stable through a read and a write")
    func sweep() throws {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<20_000 {
            // Dates between 2020 and 2040, at sub-millisecond resolution.
            let date = Date(timeIntervalSince1970: Double.random(in: 1_577_836_800...2_208_988_800, using: &rng))
            let text = ExportDate.string(date)
            let back = try ExportDate.decode(text, codingPath: [])
            #expect(ExportDate.string(back) == text)
            // Truncation: the printed instant is never later than the date,
            // except within the one microsecond allowance (plus the binary
            // error of the subtraction itself).
            let lag = date.timeIntervalSince(back)
            #expect(lag > -1.5e-6 && lag < 1e-3, "truncation, not rounding: \(text)")
        }
    }

    @Test("Rows that print the same millisecond are ordered by identifier")
    func orderOnPrintedMillisecond() throws {
        let base = utc("2027-01-15T08:30:00.000Z")
        // Measurement 9 is 0.4 ms earlier than measurement 8, but both print
        // as .000; the file order must follow the identifiers it shows.
        var session = fixture[0]
        var a = session.measurements[0], b = session.measurements[0]
        a.id = uuid(9); a.timestamp = base
        b.id = uuid(8); b.timestamp = base.addingTimeInterval(0.0004)
        session.measurements = [a, b]
        let ids = Exporter.ordered([session])[0].measurements.map(\.id)
        #expect(ids == [uuid(8), uuid(9)])
    }
}

// MARK: JSON

@Suite("JSON")
struct JSONTests {
    @Test("A JSON export reads back into the same snapshots")
    func roundTrip() throws {
        let decoded = try Exporter.decodeJSON(Exporter.data(for: fixture, format: .json))
        #expect(decoded == Exporter.ordered(fixture))
        #expect(decoded.count == 2)
    }

    @Test("The document carries the exporting build's versions")
    func versions() throws {
        let object = try JSONSerialization.jsonObject(with: Exporter.data(for: fixture, format: .json)) as! [String: Any]
        #expect(object["schema_version"] as? Int == InstrumentVersions.schema)
        #expect(object["instrument_version"] as? Int == InstrumentVersions.instrument)
    }

    @Test("A modality that disagrees with its payload is rejected")
    func modalityMismatch() throws {
        var object = try JSONSerialization.jsonObject(with: Exporter.data(for: fixture, format: .json)) as! [String: Any]
        var sessions = object["sessions"] as! [[String: Any]]
        var measurements = sessions[0]["measurements"] as! [[String: Any]]
        #expect(measurements[1]["modality"] as? String == "observation")
        measurements[1]["modality"] = "overlap"
        sessions[0]["measurements"] = measurements
        object["sessions"] = sessions
        let tampered = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: ExportError.self) { try Exporter.decodeJSON(tampered) }
    }
}

// MARK: From the store

@MainActor
@Suite("Snapshots from the store")
struct StoreSnapshotTests {
    @Test("Active sessions are copied in order with their measurements; the trash is left out")
    func fromStore() throws {
        let store = SessionStore(container: try StoreFactory.makeContainer(sync: .off, inMemory: true))
        let stamp = SessionStamp(participantCode: "P07", deviceName: "iPad", deviceCustomId: nil)
        let m = fixture[0].measurements[1]
        let kept = try store.record(m.response, context: m.context, at: m.timestamp, in: nil, stamp: stamp)
        let trashed = try store.record(m.response, context: m.context, at: m.timestamp, in: nil, stamp: stamp)
        try store.moveToTrash(trashed, at: m.timestamp)

        let snapshots = try store.exportSnapshots()
        #expect(snapshots.map(\.id) == [kept.id])
        let copied = try #require(snapshots.first?.measurements.first)
        #expect(copied.response == m.response)
        #expect(copied.context == m.context)
        #expect(copied.position == m.position)
        #expect(copied.timestamp == m.timestamp)
    }

    @Test("A stored position that disagrees with its geometry stops the export")
    func damagedPositionStopsExport() throws {
        let store = SessionStore(container: try StoreFactory.makeContainer(sync: .off, inMemory: true))
        let stamp = SessionStamp(participantCode: "P07", deviceName: "iPad", deviceCustomId: nil)
        let m = fixture[0].measurements[1]
        let session = try store.record(m.response, context: m.context, at: m.timestamp, in: nil, stamp: stamp)
        try #require(session.orderedMeasurements.first).position = 0.123
        #expect {
            try store.exportSnapshots()
        } throws: { error in
            guard case StoreError.corruptRecord(field: "position", _) = error else { return false }
            return true
        }
    }
}
