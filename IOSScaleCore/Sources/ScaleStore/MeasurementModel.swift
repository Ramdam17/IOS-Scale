import Foundation
import ScaleInstrument
import SwiftData

/// One saved measurement: the canonical response, its `position`, and the
/// passation context (`docs/DATA_DICTIONARY.md`).
///
/// The response and the context are stored as JSON in the dictionary's
/// serialized form. A CloudKit production schema can only gain fields, so
/// keeping the versioned payloads opaque lets `schema_version` evolve them
/// without a CloudKit schema change. The fields a store query or a migration
/// needs (timestamp, modality, position, versions) are plain attributes.
///
/// Stance 2: `position` is a coordinate derived from the stored geometry and
/// is never persisted without it; both are written in the same insert.
@Model
public final class MeasurementModel {
    public var id: UUID = UUID()
    public var timestamp: Date = Date(timeIntervalSince1970: 0)
    /// `ModalityID` raw value, such as `basic_ios`.
    public var modalityRaw: String = ""
    /// Coordinate in [0, 1]; nil for the categorical modality.
    public var position: Double?
    /// The response payload, JSON (`Response` coding, with its `modality` key).
    public var payloadData: Data = Data()
    /// The passation context, JSON, including `start_response`.
    public var contextData: Data = Data()
    public var schemaVersion: Int = 0
    public var instrumentVersion: Int = 0
    public var session: SessionModel?

    init(
        id: UUID, timestamp: Date, modalityRaw: String, position: Double?,
        payloadData: Data, contextData: Data, schemaVersion: Int, instrumentVersion: Int
    ) {
        self.id = id
        self.timestamp = timestamp
        self.modalityRaw = modalityRaw
        self.position = position
        self.payloadData = payloadData
        self.contextData = contextData
        self.schemaVersion = schemaVersion
        self.instrumentVersion = instrumentVersion
    }

    /// Builds a measurement after validating the response and its start
    /// configuration against the modality. Never clamps: an invalid value
    /// throws and nothing is built.
    public static func make(
        id: UUID = UUID(), response: Response, context: MeasurementContext, at timestamp: Date
    ) throws(StoreError) -> MeasurementModel {
        let config = ModalityConfig.of(response.modality)
        let position: Double?
        do {
            position = try config.position(of: response)
            // The start configuration is part of the record (stance 3) and
            // obeys the same domain as the response.
            try config.validate(context.startResponse)
        } catch {
            throw .invalidResponse(error)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload: Data
        let contextJSON: Data
        do {
            payload = try encoder.encode(response)
            contextJSON = try encoder.encode(context)
        } catch {
            throw .encodingFailed(String(describing: error))
        }
        return MeasurementModel(
            id: id, timestamp: timestamp, modalityRaw: response.modality.rawValue,
            position: position, payloadData: payload, contextData: contextJSON,
            schemaVersion: context.schemaVersion, instrumentVersion: context.instrumentVersion)
    }

    /// The modality, or nil if the stored raw value is unknown to this build.
    public var modality: ModalityID? { ModalityID(rawValue: modalityRaw) }

    /// The stored response, decoded and checked again against the
    /// instrument: its modality must match `modalityRaw` and its values must
    /// lie in their domains. A row damaged on disk or by a sync merge throws
    /// instead of reaching an export.
    public func response() throws(StoreError) -> Response {
        let response: Response
        do {
            response = try JSONDecoder().decode(Response.self, from: payloadData)
        } catch {
            throw .corruptRecord(field: "payloadData", detail: String(describing: error))
        }
        guard response.modality.rawValue == modalityRaw else {
            throw .corruptRecord(
                field: "modalityRaw", detail: "\(modalityRaw) does not match payload \(response.modality.rawValue)")
        }
        do {
            try ModalityConfig.of(response.modality).validate(response)
        } catch {
            throw .corruptRecord(field: "payloadData", detail: String(describing: error))
        }
        return response
    }

    /// The stored response, after checking that the stored `position` is the
    /// one its geometry gives. Exports read measurements through this.
    public func verifiedResponse() throws(StoreError) -> Response {
        let response = try response()
        let expected: Double?
        do {
            expected = try ModalityConfig.of(response.modality).position(of: response)
        } catch {
            throw .corruptRecord(field: "payloadData", detail: String(describing: error))
        }
        guard expected == position else {
            throw .corruptRecord(
                field: "position",
                detail: "stored \(position.map(String.init(describing:)) ?? "nil"), geometry gives \(expected.map(String.init(describing:)) ?? "nil")")
        }
        return response
    }

    /// The stored passation context, decoded.
    public func context() throws(StoreError) -> MeasurementContext {
        do {
            return try JSONDecoder().decode(MeasurementContext.self, from: contextData)
        } catch {
            throw .corruptRecord(field: "contextData", detail: String(describing: error))
        }
    }

    /// Measurements by timestamp, ties broken by identifier.
    static func chronological(_ a: MeasurementModel, _ b: MeasurementModel) -> Bool {
        if a.timestamp != b.timestamp { return a.timestamp < b.timestamp }
        return a.id.uuidString < b.id.uuidString
    }
}
