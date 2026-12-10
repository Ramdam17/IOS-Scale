import CloudKit

/// Erases the app's records from the user's private iCloud database.
///
/// "Clear all data" must also remove what already reached iCloud, including
/// when sync has since been turned off and local deletions no longer
/// propagate. A protocol, so the engine and its tests can use a double.
public protocol CloudRecordEraser: Sendable {
    func eraseAllRecords() async throws
}

/// Deletes the record zone that SwiftData's CloudKit mirroring writes to.
///
/// Not exercised by unit tests: it needs a signed app, an iCloud account and
/// the CloudKit entitlement. It is to be checked on a device.
public struct CloudKitZoneEraser: CloudRecordEraser {
    /// The zone used by the Core Data / SwiftData CloudKit mirroring.
    public static let mirroringZoneName = "com.apple.coredata.cloudkit.zone"

    public let containerIdentifier: String

    public init(containerIdentifier: String) {
        self.containerIdentifier = containerIdentifier
    }

    public func eraseAllRecords() async throws {
        let database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
        let zoneID = CKRecordZone.ID(zoneName: Self.mirroringZoneName, ownerName: CKCurrentUserDefaultName)
        do {
            _ = try await database.deleteRecordZone(withID: zoneID)
        } catch let error as CKError where error.code == .zoneNotFound {
            // Nothing was ever synced, or the zone is already gone.
        }
    }
}
