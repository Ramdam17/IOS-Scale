import Foundation
import SwiftData

/// Participant and device context stamped on a session when it is created.
/// The participant code lives in memory only and is reset at every launch,
/// so it is passed in rather than read from any persistent setting.
public struct SessionStamp: Sendable, Equatable {
    /// Participant code typed by the researcher; nil for a guest session.
    public var participantCode: String?
    /// System device name (iOS returns the generic model name, such as "iPad").
    public var deviceName: String
    /// Researcher-defined device label, such as "iPad-Labo-2".
    public var deviceCustomId: String?

    public init(participantCode: String?, deviceName: String, deviceCustomId: String?) {
        self.participantCode = participantCode
        self.deviceName = deviceName
        self.deviceCustomId = deviceCustomId
    }
}

/// One passation session: the measurements taken in a row, with the
/// participant and device context in effect when the first one was saved.
///
/// CloudKit compatibility requires a default value on every attribute and an
/// optional relationship. The soft-delete flag is `deletedAt`, exposed as
/// `isInTrash`, because `isDeleted` would shadow a `PersistentModel` member.
@Model
public final class SessionModel {
    public var id: UUID = UUID()
    public var createdAt: Date = Date(timeIntervalSince1970: 0)
    public var participantCode: String?
    public var deviceName: String = ""
    public var deviceCustomId: String?
    /// Free-text researcher notes; not meant to hold identities (stance 6).
    public var notes: String = ""
    /// Set when the session is moved to the trash; nil while active.
    public var deletedAt: Date?

    /// Unordered, as every SwiftData to-many relationship; read
    /// `orderedMeasurements` instead.
    @Relationship(deleteRule: .cascade, inverse: \MeasurementModel.session)
    public var measurements: [MeasurementModel]? = []

    public init(id: UUID = UUID(), createdAt: Date, stamp: SessionStamp) {
        self.id = id
        self.createdAt = createdAt
        self.participantCode = stamp.participantCode
        self.deviceName = stamp.deviceName
        self.deviceCustomId = stamp.deviceCustomId
    }

    /// True once the session is in the trash.
    public var isInTrash: Bool { deletedAt != nil }

    /// Measurements by timestamp, ties broken by identifier so that the
    /// order is deterministic everywhere (history, export).
    public var orderedMeasurements: [MeasurementModel] {
        (measurements ?? []).sorted(by: MeasurementModel.chronological)
    }

    /// Sessions by creation date, ties broken by identifier.
    static func chronological(_ a: SessionModel, _ b: SessionModel) -> Bool {
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }
}
