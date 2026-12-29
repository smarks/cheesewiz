import Foundation
import SwiftData

/// Where the book is kept.
public enum BookLocation: Sendable {
    /// A store file at this address.
    case onDisk(URL)
    /// A store that is gone when its container is; for tests and previews.
    case inMemory
}

/// Whether the book syncs through iCloud. Sync is off until phase 8 of docs/plan.md, which
/// adds the case that carries the iCloud container's identifier.
public enum BookSync: Sendable {
    case off
}

/// The one place that builds the book's `ModelContainer`.
public enum BookContainer {
    public static func make(at location: BookLocation, sync: BookSync) throws -> ModelContainer {
        let schema = Schema(versionedSchema: BookSchemaV1.self)
        let database = cloudKitDatabase(for: sync)
        let configuration =
            switch location {
            case .onDisk(let address):
                ModelConfiguration(schema: schema, url: address, cloudKitDatabase: database)
            case .inMemory:
                ModelConfiguration(
                    schema: schema,
                    isStoredInMemoryOnly: true,
                    cloudKitDatabase: database
                )
            }
        return try ModelContainer(
            for: schema,
            migrationPlan: BookMigrationPlan.self,
            configurations: configuration
        )
    }

    /// SwiftData's own default is to sync whenever the app has an iCloud entitlement, so
    /// the choice is always stated.
    private static func cloudKitDatabase(
        for sync: BookSync
    ) -> ModelConfiguration.CloudKitDatabase {
        switch sync {
        case .off: .none
        }
    }
}
