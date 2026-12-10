import Foundation
import SwiftData

/// Whether the store mirrors to the user's private iCloud database.
///
/// Off by default, until the researcher makes an explicit choice: some
/// research contexts require participant data to stay on the device.
public enum SyncMode: String, Sendable, CaseIterable, Codable {
    case off
    case iCloud = "icloud"

    /// The mode in effect before any explicit choice.
    public static let defaultMode: SyncMode = .off
}

/// Builds the v2 model container. Toggling sync recreates the container with
/// the other `cloudKitDatabase` setting, so the switch is real and not a
/// cosmetic flag.
public enum StoreFactory {
    /// The v2 schema.
    public static let schema = Schema([SessionModel.self, MeasurementModel.self])

    /// The on-disk store name. Distinct from the v1 store, whose data is
    /// not migrated: v2 starts from a fresh store in the same app container.
    public static let storeName = "IOSScale-v2"

    /// The iCloud container the store mirrors to, as declared in the app's
    /// entitlements. Named explicitly rather than left to `.automatic`, so
    /// that the mirroring and `CloudKitZoneEraser` always address the same
    /// container.
    public static let cloudKitContainerIdentifier = "iCloud.com.remyramadour.iosscale"

    /// The configuration for a sync mode. An in-memory store never syncs.
    public static func configuration(sync: SyncMode, inMemory: Bool = false) -> ModelConfiguration {
        ModelConfiguration(
            storeName,
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: (sync == .iCloud && !inMemory) ? .private(cloudKitContainerIdentifier) : .none)
    }

    /// Creates the container. Throws instead of crashing, so the app can
    /// report a store that cannot open.
    public static func makeContainer(sync: SyncMode, inMemory: Bool = false) throws(StoreError) -> ModelContainer {
        do {
            return try ModelContainer(for: schema, configurations: [configuration(sync: sync, inMemory: inMemory)])
        } catch {
            throw .containerFailed(String(describing: error))
        }
    }
}
