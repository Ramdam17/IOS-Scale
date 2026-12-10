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

    /// Saves one measurement. When `session` is nil, the session is created
    /// now, stamped with `stamp`, so that a session row exists only once it
    /// holds a measurement (no empty sessions in the store or in iCloud).
    ///
    /// - Returns: the session that holds the measurement, to pass back on the
    ///   next save of the same passation.
    /// - Throws: `.invalidResponse` before anything is written, or
    ///   `.saveFailed` after rolling back; in both cases the store is unchanged.
    @discardableResult
    public func record(
        _ response: Response, context measurementContext: MeasurementContext, at timestamp: Date,
        in session: SessionModel?, stamp: SessionStamp
    ) throws(StoreError) -> SessionModel {
        let measurement = try MeasurementModel.make(response: response, context: measurementContext, at: timestamp)
        let target = session ?? SessionModel(createdAt: timestamp, stamp: stamp)
        if session == nil { context.insert(target) }
        context.insert(measurement)
        measurement.session = target
        try save()
        return target
    }

    // MARK: Reading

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
    public func clearLocalData() throws(StoreError) {
        do {
            try context.delete(model: MeasurementModel.self)
            try context.delete(model: SessionModel.self)
        } catch {
            context.rollback()
            throw .saveFailed(String(describing: error))
        }
        try save()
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
