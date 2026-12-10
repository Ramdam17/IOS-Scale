import Foundation
import ScaleInstrument
import SwiftData

/// Every write the app makes to the store. Each operation ends with a real
/// `ModelContext.save()`; a failed save rolls back the pending changes and
/// throws, so a measurement is either stored or reported, never silently lost.
///
/// Main-actor bound, like the engine that drives it and the main context it
/// wraps.
@MainActor
public struct SessionStore {
    /// Held so that the context stays valid: a `ModelContext` does not keep
    /// its container alive, and using it after the container is released
    /// traps.
    public let container: ModelContainer
    public let context: ModelContext

    public init(container: ModelContainer) {
        self.container = container
        self.context = container.mainContext
    }

    // MARK: Recording

    /// Saves one measurement. When `sessionID` is nil, the session is created
    /// now, stamped with `stamp`, so that a session row exists only once it
    /// holds a measurement (no empty sessions in the store or in iCloud).
    ///
    /// The session is named by its identifier and looked up again in this
    /// store's context on every save, rather than passed as a model object. A
    /// held model may have been deleted since (clear all data, permanent
    /// delete, a deletion synced from another device) or may belong to an
    /// earlier container; relating a measurement to it would either store
    /// nothing while reporting success, or trap.
    ///
    /// - Returns: the session that holds the measurement; pass its `id` back
    ///   on the next save of the same passation.
    /// - Throws: `.invalidResponse` before anything is written;
    ///   `.sessionNotFound` or `.sessionInTrash` when the named session can no
    ///   longer receive measurements; `.saveFailed` after rolling back. In
    ///   every case the store is unchanged.
    @discardableResult
    public func record(
        _ response: Response, context measurementContext: MeasurementContext, at timestamp: Date,
        in sessionID: UUID?, stamp: SessionStamp
    ) throws(StoreError) -> SessionModel {
        let measurement = try MeasurementModel.make(response: response, context: measurementContext, at: timestamp)
        let target: SessionModel
        if let sessionID {
            guard let existing = try session(withID: sessionID) else { throw .sessionNotFound(sessionID) }
            guard existing.deletedAt == nil else { throw .sessionInTrash(sessionID) }
            target = existing
        } else {
            target = SessionModel(createdAt: timestamp, stamp: stamp)
            context.insert(target)
        }
        context.insert(measurement)
        measurement.session = target
        try save()
        return target
    }

    // MARK: Reading

    /// The session with this identifier, trashed or not, or nil if none
    /// exists in the store.
    public func session(withID id: UUID) throws(StoreError) -> SessionModel? {
        var descriptor = FetchDescriptor<SessionModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        do {
            return try context.fetch(descriptor).first
        } catch {
            throw .fetchFailed(String(describing: error))
        }
    }

    /// Sessions not in the trash, oldest first.
    public func activeSessions() throws(StoreError) -> [SessionModel] {
        try fetchSessions(#Predicate { $0.deletedAt == nil })
    }

    /// Sessions in the trash, oldest first.
    public func trashedSessions() throws(StoreError) -> [SessionModel] {
        try fetchSessions(#Predicate { $0.deletedAt != nil })
    }

    // MARK: Trash

    /// Moves a session to the trash. It disappears from history and export
    /// but can be restored.
    public func moveToTrash(_ session: SessionModel, at date: Date) throws(StoreError) {
        session.deletedAt = date
        try save()
    }

    /// Brings a session back from the trash.
    public func restore(_ session: SessionModel) throws(StoreError) {
        session.deletedAt = nil
        try save()
    }

    /// Deletes a session and its measurements for good.
    public func deletePermanently(_ session: SessionModel) throws(StoreError) {
        context.delete(session)
        try save()
    }

    /// Deletes every session in the trash for good.
    public func emptyTrash() throws(StoreError) {
        for session in try trashedSessions() { context.delete(session) }
        try save()
    }

    // MARK: Clear all data

    /// Deletes every session and every measurement in the local store,
    /// including measurements that lost their session. With sync on, the
    /// deletions propagate to iCloud through the mirroring container; with
    /// sync off, records already in iCloud are erased separately by
    /// `CloudRecordEraser`.
    ///
    /// Records are fetched and deleted one by one rather than with the batch
    /// `delete(model:)`. A batch delete leaves model objects already loaded in
    /// memory attached to their context and still listing their
    /// relationships, while a per-object delete detaches them once saved
    /// (`modelContext` becomes nil), so no view or engine keeps working on a
    /// ghost. A per-object delete is also a pending change, rolled back with
    /// the rest if the save fails.
    public func clearLocalData() throws(StoreError) {
        let measurements: [MeasurementModel]
        let sessions: [SessionModel]
        do {
            measurements = try context.fetch(FetchDescriptor<MeasurementModel>())
            sessions = try context.fetch(FetchDescriptor<SessionModel>())
        } catch {
            throw .fetchFailed(String(describing: error))
        }
        for measurement in measurements { context.delete(measurement) }
        for session in sessions { context.delete(session) }
        try save()
    }

    /// "Clear all data": erases every local record, then the app's records in
    /// iCloud, whatever the sync mode.
    ///
    /// The local wipe runs first. With sync on, its deletions are already
    /// mirrored, and nothing local remains that the mirroring could upload
    /// again after the zone is gone. The iCloud erase always runs, because
    /// records may have reached iCloud while sync was on earlier.
    ///
    /// - Throws: `ClearAllDataError.localFailed` if the local wipe fails, in
    ///   which case nothing was erased anywhere; `ClearAllDataError.cloudFailed`
    ///   if the local data is gone but iCloud could not be erased, so the app
    ///   can say so and offer a retry.
    public func clearAllData(cloud eraser: some CloudRecordEraser) async throws(ClearAllDataError) {
        do {
            try clearLocalData()
        } catch {
            throw .localFailed(error)
        }
        do {
            try await eraser.eraseAllRecords()
        } catch {
            throw .cloudFailed(String(describing: error))
        }
    }

    // MARK: Private

    private func fetchSessions(_ predicate: Predicate<SessionModel>) throws(StoreError) -> [SessionModel] {
        do {
            return try context.fetch(FetchDescriptor(predicate: predicate)).sorted(by: SessionModel.chronological)
        } catch {
            throw .fetchFailed(String(describing: error))
        }
    }

    private func save() throws(StoreError) {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw .saveFailed(String(describing: error))
        }
    }
}
