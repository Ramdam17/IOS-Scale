import Foundation
import ScaleInstrument

/// An export file format.
public enum ExportFormat: String, Sendable, CaseIterable {
    case csv
    case tsv
    case json

    public var fileExtension: String { rawValue }
}

/// A failure while writing an export.
public enum ExportError: Error, Equatable, Sendable {
    case encodingFailed(String)
    case decodingFailed(String)
}

/// Writes sessions to CSV, TSV and JSON (`docs/DATA_DICTIONARY.md`, "Export
/// formats"). Pure functions of `Sendable` snapshots, safe to run off the
/// main actor.
///
/// Every format excludes trashed sessions and orders rows by session
/// creation date, then measurement timestamp, ties broken by identifier.
public enum Exporter {
    // MARK: Entry points

    /// The file contents for a format, UTF-8 without byte-order mark.
    public static func data(for sessions: [SessionSnapshot], format: ExportFormat) throws(ExportError) -> Data {
        switch format {
        case .csv: Data(table(for: sessions, separator: ",").utf8)
        case .tsv: Data(table(for: sessions, separator: "\t").utf8)
        case .json: try json(for: sessions)
        }
    }

    /// `ios-scale_{participant|all}_{yyyy-MM-dd_HHmmss}.{ext}`, with the date
    /// in the given time zone. Characters other than letters, digits, `-` and
    /// `_` in the participant code become `-`, so the name is safe on every
    /// file system.
    public static func filename(
        participantCode: String?, date: Date, format: ExportFormat, timeZone: TimeZone = .current
    ) -> String {
        let scope: String
        if let code = participantCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            scope = String(code.unicodeScalars.map { scalar in
                CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_"
                    ? Character(scalar) : "-"
            })
        } else {
            scope = "all"
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        func pad(_ v: Int?, _ width: Int) -> String {
            let s = String(v ?? 0)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        let stamp = "\(pad(c.year, 4))-\(pad(c.month, 2))-\(pad(c.day, 2))_\(pad(c.hour, 2))\(pad(c.minute, 2))\(pad(c.second, 2))"
        return "ios-scale_\(scope)_\(stamp).\(format.fileExtension)"
    }

    /// Reads a JSON export back into snapshots.
    public static func decodeJSON(_ data: Data) throws(ExportError) -> [SessionSnapshot] {
        do {
            return try JSONDecoder().decode(JSONExport.self, from: data).sessions
        } catch {
            throw .decodingFailed(String(describing: error))
        }
    }

    // MARK: Columns

    /// Session columns.
    static let sessionColumns = [
        "session_id", "session_created_at", "participant_code",
        "device_name", "device_custom_id", "session_notes",
    ]

    /// Measurement identity columns.
    static let identityColumns = ["measurement_id", "timestamp", "modality", "position"]

    /// Payload columns, prefixed by modality, in dictionary order.
    static let payloadColumns: [String] = ModalityID.allCases.flatMap { modality in
        payloadFields(of: modality).map { "\(modality.rawValue)_\($0)" }
    }

    /// Context columns: every context field except `start_response`, which
    /// has its own prefixed columns.
    static let contextColumns: [String] = MeasurementContext.fieldNames.filter { $0 != "start_response" }

    /// The full CSV/TSV header, in order: 6 + 4 + 19 + 19 + 21 = 69 columns.
    public static let columns: [String] =
        sessionColumns + identityColumns + payloadColumns + payloadColumns.map { "start_\($0)" } + contextColumns

    /// Serialized payload field names of a modality, as in its JSON payload.
    static func payloadFields(of modality: ModalityID) -> [String] {
        switch modality {
        case .basicIOS, .overlap, .identification, .projection, .attribution: ["d", "r"]
        case .advancedIOS: ["d", "r_self", "r_other"]
        case .setMembership: ["state", "self_position", "other_position"]
        case .proximity: ["self_position", "other_position"]
        case .observation: ["y"]
        }
    }

    /// The payload cells of a response, keyed by prefixed column name.
    static func payloadCells(_ response: Response) -> [String: String] {
        let prefix = response.modality.rawValue + "_"
        let fields: [(String, String)]
        switch response {
        case .basicIOS(let p), .overlap(let p), .identification(let p), .projection(let p), .attribution(let p):
            fields = [("d", number(p.d)), ("r", number(p.r))]
        case .advancedIOS(let p):
            fields = [("d", number(p.d)), ("r_self", number(p.rSelf)), ("r_other", number(p.rOther))]
        case .setMembership(let p):
            fields = [("state", p.state.rawValue), ("self_position", number(p.selfPosition)),
                      ("other_position", number(p.otherPosition))]
        case .proximity(let p):
            fields = [("self_position", number(p.selfPosition)), ("other_position", number(p.otherPosition))]
        case .observation(let p):
            fields = [("y", number(p.y))]
        }
        return Dictionary(uniqueKeysWithValues: fields.map { (prefix + $0.0, $0.1) })
    }

    // MARK: Table

    static func table(for sessions: [SessionSnapshot], separator: Character) -> String {
        var out = ""
        appendRecord(columns, separator: separator, to: &out)
        for (session, measurement) in rows(sessions) {
            appendRecord(cells(session: session, measurement: measurement), separator: separator, to: &out)
        }
        return out
    }

    /// Active sessions and their measurements, in export order.
    static func rows(_ sessions: [SessionSnapshot]) -> [(SessionSnapshot, MeasurementSnapshot)] {
        ordered(sessions).flatMap { session in session.measurements.map { (session, $0) } }
    }

    /// Active sessions, sorted, each with its measurements sorted. Order is
    /// decided on the millisecond the file shows, so rows that print the
    /// same timestamp are ordered by identifier, as the reader can check.
    static func ordered(_ sessions: [SessionSnapshot]) -> [SessionSnapshot] {
        sessions
            .filter { $0.deletedAt == nil }
            .sorted { a, b in
                let (ta, tb) = (ExportDate.milliseconds(a.createdAt), ExportDate.milliseconds(b.createdAt))
                return ta != tb ? ta < tb : a.id.uuidString < b.id.uuidString
            }
            .map { session in
                var s = session
                s.measurements.sort { a, b in
                    let (ta, tb) = (ExportDate.milliseconds(a.timestamp), ExportDate.milliseconds(b.timestamp))
                    return ta != tb ? ta < tb : a.id.uuidString < b.id.uuidString
                }
                return s
            }
    }

    static func cells(session s: SessionSnapshot, measurement m: MeasurementSnapshot) -> [String] {
        let ctx = m.context
        let payload = payloadCells(m.response)
        let start = payloadCells(ctx.startResponse)
        var row = [
            s.id.uuidString, ExportDate.string(s.createdAt), s.participantCode ?? "",
            s.deviceName, s.deviceCustomId ?? "", s.notes,
            m.id.uuidString, ExportDate.string(m.timestamp), m.modality.rawValue, m.position.map(number) ?? "",
        ]
        row += payloadColumns.map { payload[$0] ?? "" }
        row += payloadColumns.map { start[$0] ?? "" }
        row += [
            ctx.style.rawValue, ctx.colorScheme.rawValue, bool(ctx.showsValue), bool(ctx.showsLabels),
            bool(ctx.celebrations), ctx.language, ctx.resetBehavior.rawValue, String(ctx.durationMs),
            ctx.deviceModel, ctx.orientation.rawValue, number(ctx.windowWidthPt), number(ctx.windowHeightPt),
            number(ctx.pointsPerUnit), bool(ctx.increaseContrast), bool(ctx.reduceTransparency),
            ctx.dynamicTypeSize.rawValue, bool(ctx.boldText), bool(ctx.invertColors), ctx.appVersion,
            String(ctx.schemaVersion), String(ctx.instrumentVersion),
        ]
        return row
    }

    /// One record, RFC 4180: CRLF line ending; a field holding the separator,
    /// a double quote, CR or LF is quoted, with inner quotes doubled.
    static func appendRecord(_ fields: [String], separator: Character, to out: inout String) {
        out += fields.map { escape($0, separator: separator) }.joined(separator: String(separator))
        out += "\r\n"
    }

    static func escape(_ field: String, separator: Character) -> String {
        let needsQuotes = field.contains { $0 == separator || $0 == "\"" || $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Shortest decimal that reads back to the same double, dot as decimal
    /// point whatever the locale (`Double.description` is locale-independent).
    static func number(_ value: Double) -> String { value.description }

    static func bool(_ value: Bool) -> String { value ? "true" : "false" }

    // MARK: JSON

    /// The JSON document: the exporting build's versions and the sessions.
    struct JSONExport: Codable {
        var schemaVersion: Int
        var instrumentVersion: Int
        var sessions: [SessionSnapshot]

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
            case instrumentVersion = "instrument_version"
            case sessions
        }
    }

    static func json(for sessions: [SessionSnapshot]) throws(ExportError) -> Data {
        let document = JSONExport(
            schemaVersion: InstrumentVersions.schema, instrumentVersion: InstrumentVersions.instrument,
            sessions: ordered(sessions))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            return try encoder.encode(document)
        } catch {
            throw .encodingFailed(String(describing: error))
        }
    }
}
