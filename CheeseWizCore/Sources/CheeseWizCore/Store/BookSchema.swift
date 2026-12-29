import SwiftData

/// The first version of the book's schema, and the one list of its models.
///
/// Once the schema is in CloudKit's production environment, record types and fields can be
/// added to it but never removed or retyped. A change to a model therefore starts a new
/// version here, with the models as they were kept under this one.
enum BookSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            Cheese.self,
            AttributeValue.self,
            Photo.self,
            PhotoOriginal.self,
            Recipe.self,
            Tasting.self,
            Batch.self,
            JournalEntry.self,
            Removal.self,
            StarterReceipt.self,
        ]
    }
}

/// How a store written under an older schema is brought to the current one. There is one
/// version so far, so there is nothing to do; CloudKit allows only the migrations that
/// SwiftData can work out for itself, so later stages will be lightweight ones.
enum BookMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [BookSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
