import Foundation
import ScaleInstrument

/// A failure of the persistent store. Every case carries enough detail to be
/// logged and shown with a retry; no store operation fails silently.
public enum StoreError: Error, Equatable, Sendable {
    /// The response or its start configuration violates the instrument
    /// (out of domain, wrong modality). Nothing was written.
    case invalidResponse(InstrumentError)
    /// A payload or context could not be encoded. Nothing was written.
    case encodingFailed(String)
    /// The session named for a save no longer exists in the store (deleted
    /// locally or by a synced deletion). Nothing was written.
    case sessionNotFound(UUID)
    /// The session named for a save is in the trash and cannot receive new
    /// measurements. Nothing was written.
    case sessionInTrash(UUID)
    /// A stored record cannot be read back into instrument types.
    case corruptRecord(field: String, detail: String)
    /// `ModelContext.save()` failed; pending changes were rolled back.
    case saveFailed(String)
    /// A fetch failed.
    case fetchFailed(String)
    /// The model container could not be created.
    case containerFailed(String)
}

/// A failure of "clear all data", saying how far the erase went.
public enum ClearAllDataError: Error, Equatable, Sendable {
    /// The local wipe failed and was rolled back; nothing was erased, locally
    /// or in iCloud.
    case localFailed(StoreError)
    /// Every local record is gone, but the iCloud records could not be
    /// erased; some may remain until a retry succeeds.
    case cloudFailed(String)
}
