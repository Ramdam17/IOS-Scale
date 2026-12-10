import Foundation
import ScaleInstrument
import ScaleStore

/// A plain, `Sendable` copy of one session and its measurements. Built on
/// the main actor from the store models, then encoded off it.
///
/// Its JSON coding is the export's JSON format (`docs/DATA_DICTIONARY.md`,
/// "Export formats"): snake_case keys, timestamps in ISO 8601 UTC with
/// milliseconds.
public struct SessionSnapshot: Sendable, Equatable, Codable {
    public var id: UUID
    public var createdAt: Date
    public var participantCode: String?
    public var deviceName: String
    public var deviceCustomId: String?
    public var notes: String
    /// Set when the session is in the trash. Every format excludes such
    /// sessions; the field is not written.
    public var deletedAt: Date?
    public var measurements: [MeasurementSnapshot]

    public init(
        id: UUID, createdAt: Date, participantCode: String?, deviceName: String,
        deviceCustomId: String?, notes: String, deletedAt: Date?, measurements: [MeasurementSnapshot]
    ) {
        self.id = id
        self.createdAt = createdAt
        self.participantCode = participantCode
        self.deviceName = deviceName
        self.deviceCustomId = deviceCustomId
        self.notes = notes
        self.deletedAt = deletedAt
        self.measurements = measurements
    }

    enum CodingKeys: String, CodingKey {
        case id = "session_id"
        case createdAt = "created_at"
        case participantCode = "participant_code"
        case deviceName = "device_name"
        case deviceCustomId = "device_custom_id"
        case notes
        case measurements
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        createdAt = try ExportDate.decode(c.decode(String.self, forKey: .createdAt), codingPath: c.codingPath)
        participantCode = try c.decodeIfPresent(String.self, forKey: .participantCode)
        deviceName = try c.decode(String.self, forKey: .deviceName)
        deviceCustomId = try c.decodeIfPresent(String.self, forKey: .deviceCustomId)
        notes = try c.decode(String.self, forKey: .notes)
        deletedAt = nil
        measurements = try c.decode([MeasurementSnapshot].self, forKey: .measurements)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(ExportDate.string(createdAt), forKey: .createdAt)
        // Explicit nulls, so that every session object has the same keys.
        try c.encode(participantCode, forKey: .participantCode)
        try c.encode(deviceName, forKey: .deviceName)
        try c.encode(deviceCustomId, forKey: .deviceCustomId)
        try c.encode(notes, forKey: .notes)
        try c.encode(measurements, forKey: .measurements)
    }
}

/// A plain copy of one measurement: canonical response, `position`, and the
/// passation context (which holds `start_response`).
public struct MeasurementSnapshot: Sendable, Equatable, Codable {
    public var id: UUID
    public var timestamp: Date
    public var response: Response
    public var position: Double?
    public var context: MeasurementContext

    public init(id: UUID, timestamp: Date, response: Response, position: Double?, context: MeasurementContext) {
        self.id = id
        self.timestamp = timestamp
        self.response = response
        self.position = position
        self.context = context
    }

    public var modality: ModalityID { response.modality }

    enum CodingKeys: String, CodingKey {
        case id = "measurement_id"
        case timestamp
        case modality
        case position
        case response
        case context
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        timestamp = try ExportDate.decode(c.decode(String.self, forKey: .timestamp), codingPath: c.codingPath)
        response = try c.decode(Response.self, forKey: .response)
        position = try c.decodeIfPresent(Double.self, forKey: .position)
        context = try c.decode(MeasurementContext.self, forKey: .context)
        let modality = try c.decode(ModalityID.self, forKey: .modality)
        guard modality == response.modality else {
            throw DecodingError.dataCorruptedError(
                forKey: .modality, in: c, debugDescription: "modality disagrees with the response payload")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(ExportDate.string(timestamp), forKey: .timestamp)
        try c.encode(response.modality, forKey: .modality)
        try c.encode(position, forKey: .position)
        try c.encode(response, forKey: .response)
        try c.encode(context, forKey: .context)
    }
}

// MARK: Building from the store

extension SessionSnapshot {
    /// Copies a stored session, decoding every measurement. A record that
    /// cannot be decoded, or whose position disagrees with its geometry,
    /// throws: an export never skips or passes on damaged data silently.
    @MainActor
    public init(_ model: SessionModel) throws(StoreError) {
        var measurements: [MeasurementSnapshot] = []
        for m in model.orderedMeasurements {
            measurements.append(MeasurementSnapshot(
                id: m.id, timestamp: m.timestamp, response: try m.verifiedResponse(),
                position: m.position, context: try m.context()))
        }
        self.init(
            id: model.id, createdAt: model.createdAt, participantCode: model.participantCode,
            deviceName: model.deviceName, deviceCustomId: model.deviceCustomId, notes: model.notes,
            deletedAt: model.deletedAt, measurements: measurements)
    }
}

extension SessionStore {
    /// Snapshots of every session outside the trash, oldest first.
    public func exportSnapshots() throws(StoreError) -> [SessionSnapshot] {
        var result: [SessionSnapshot] = []
        for session in try activeSessions() { result.append(try SessionSnapshot(session)) }
        return result
    }
}

// MARK: Dates

/// Timestamps in every format: ISO 8601, UTC, milliseconds
/// (`2027-01-15T08:30:00.250Z`). Sub-millisecond precision is not kept.
///
/// A `Date` is a binary floating-point count of seconds, so a millisecond
/// value such as `.001` is held as `.000999…` or `.001000…`. Formatting the
/// `Date` directly truncates the first to `.000`, and a parsed timestamp
/// then fails to print back as itself. The export therefore goes through an
/// integer count of milliseconds: truncated on the way out, with a one
/// microsecond allowance for the representation error, and rounded to the
/// nearest millisecond on the way in. A timestamp read from an export prints
/// back identically.
enum ExportDate {
    /// Absorbs binary representation error (a few hundred nanoseconds at
    /// present-day dates), far below the millisecond the export keeps.
    static let representationAllowance = 1e-3  // milliseconds

    private static let wholeSeconds = Date.ISO8601FormatStyle(timeZone: .gmt)
    private static let parser = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .gmt)

    /// Milliseconds since 1970, truncated: the instant the export writes.
    static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000 + representationAllowance).rounded(.down))
    }

    static func string(_ date: Date) -> String {
        let ms = milliseconds(date)
        let (seconds, fraction) = ms.quotientAndRemainder(dividingBy: 1_000)
        // Floor division, so that instants before 1970 keep a positive fraction.
        let (s, f) = fraction < 0 ? (seconds - 1, fraction + 1_000) : (seconds, fraction)
        // A whole number of seconds is exact in binary, so this formatting
        // cannot drift; the milliseconds are appended as integer digits.
        var text = Date(timeIntervalSince1970: TimeInterval(s)).formatted(wholeSeconds)
        text.removeLast()  // the trailing "Z"
        return text + "." + String(repeating: "0", count: f < 10 ? 2 : f < 100 ? 1 : 0) + String(f) + "Z"
    }

    static func decode(_ string: String, codingPath: [any CodingKey]) throws -> Date {
        let parsed: Date
        do {
            parsed = try parser.parse(string)
        } catch {
            throw DecodingError.dataCorrupted(.init(codingPath: codingPath, debugDescription: "not an ISO 8601 timestamp: \(string)"))
        }
        let ms = (parsed.timeIntervalSince1970 * 1_000).rounded()
        return Date(timeIntervalSince1970: ms / 1_000)
    }
}
