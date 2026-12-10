import ScaleInstrument

/// A failure of the persistent store. Every case carries enough detail to be
/// logged and shown with a retry; no store operation fails silently.
public enum StoreError: Error, Equatable, Sendable {
    /// The response or its start configuration violates the instrument
    /// (out of domain, wrong modality). Nothing was written.
    case invalidResponse(InstrumentError)
    /// A payload or context could not be encoded. Nothing was written.
    case encodingFailed(String)
    /// A stored record cannot be read back into instrument types.
    case corruptRecord(field: String, detail: String)
    /// `ModelContext.save()` failed; pending changes were rolled back.
    case saveFailed(String)
    /// A fetch failed.
    case fetchFailed(String)
    /// The model container could not be created.
    case containerFailed(String)
}
