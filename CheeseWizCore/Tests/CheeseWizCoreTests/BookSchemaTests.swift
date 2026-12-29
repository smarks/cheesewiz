import SwiftData
import Testing

@testable import CheeseWizCore

struct BookSchemaTests {
    /// The schema as CloudKit will come to hold it. Once it is in production, record types
    /// and fields can be added but never removed or retyped, so a change here is never a
    /// slip to wave through: it goes with a new schema version, and is additive.
    static let recorded = """
        AttributeValue
          createdDate: Date
          kindKey: String
          latitude: Optional<Double>
          longitude: Optional<Double>
          mergedIntoIdentifier: Optional<UUID>
          name: String
          recordIdentifier: UUID
          spanMeters: Optional<Double>
          starterKey: Optional<String>
          cheeses -> many Cheese, nullify, inverse attributeValues
        Batch
          createdDate: Date
          madeOn: Date
          milkSource: String
          openedOn: Optional<Date>
          recordIdentifier: UUID
          verdictNotes: String
          verdictStars: Optional<Int>
          cheese -> one Cheese, nullify, inverse batches
          journalEntries -> many JournalEntry, cascade, inverse batch
          recipe -> one Recipe, nullify, inverse batches
        Cheese
          about: String
          createdDate: Date
          defaultPhotoIdentifier: Optional<UUID>
          mergedIntoIdentifier: Optional<UUID>
          modifiedDate: Date
          name: String
          recordIdentifier: UUID
          starterKey: Optional<String>
          attributeValues -> many AttributeValue, nullify, inverse cheeses
          batches -> many Batch, cascade, inverse cheese
          photos -> many Photo, cascade, inverse cheese
          recipes -> many Recipe, nullify, inverse cheeses
          tastings -> many Tasting, cascade, inverse cheese
        JournalEntry
          createdDate: Date
          date: Date
          recordIdentifier: UUID
          text: String
          batch -> one Batch, nullify, inverse journalEntries
          photos -> many Photo, cascade, inverse journalEntry
        Photo
          caption: String
          changesMade: Optional<String>
          createdDate: Date
          credit: Optional<String>
          latitude: Optional<Double>
          license: Optional<String>
          licenseURL: Optional<URL>
          longitude: Optional<Double>
          placeName: Optional<String>
          recordIdentifier: UUID
          sourceURL: Optional<URL>
          starterKey: Optional<String>
          takenOn: Optional<Date>
          thumbnail: Optional<Data>
          cheese -> one Cheese, nullify, inverse photos
          journalEntry -> one JournalEntry, nullify, inverse photos
          original -> one PhotoOriginal, cascade, inverse photo
          recipe -> one Recipe, nullify, inverse photos
          tasting -> one Tasting, nullify, inverse photos
        PhotoOriginal
          createdDate: Date
          imageData: Optional<Data>, external
          recordIdentifier: UUID
          photo -> one Photo, nullify, inverse original
        Recipe
          createdDate: Date
          defaultPhotoIdentifier: Optional<UUID>
          ingredients: String
          kindKey: String
          modifiedDate: Date
          name: String
          recordIdentifier: UUID
          steps: String
          batches -> many Batch, nullify, inverse recipe
          cheeses -> many Cheese, nullify, inverse recipes
          photos -> many Photo, cascade, inverse recipe
        Removal
          actionKey: String
          createdDate: Date
          recordIdentifier: UUID
          target: String
        StarterReceipt
          createdDate: Date
          recordIdentifier: UUID
          starterVersion: Int
        Tasting
          createdDate: Date
          date: Date
          notes: String
          ratingStars: Optional<Int>
          recordIdentifier: UUID
          whereBought: String
          cheese -> one Cheese, nullify, inverse tastings
          photos -> many Photo, cascade, inverse tasting
        """

    @Test func theSchemaIsTheOneRecorded() {
        let schema = Schema(versionedSchema: BookSchemaV1.self)
        let lines = schema.entities.sorted { $0.name < $1.name }.flatMap { entity in
            [entity.name]
                + entity.attributes.sorted { $0.name < $1.name }.map { attribute in
                    let storage = attribute.options.contains(.externalStorage) ? ", external" : ""
                    return "  \(attribute.name): \(attribute.valueType)\(storage)"
                }
                + entity.relationships.sorted { $0.name < $1.name }.map { relationship in
                    let count = relationship.isToOneRelationship ? "one" : "many"
                    return "  \(relationship.name) -> \(count) \(relationship.destination),"
                        + " \(relationship.deleteRule), inverse \(relationship.inverseName ?? "none")"
                }
        }
        #expect(lines.joined(separator: "\n") == Self.recorded)
    }

    @Test func everyModelCarriesAnIdentifierAndACreatedDate() {
        let schema = Schema(versionedSchema: BookSchemaV1.self)
        for entity in schema.entities {
            let types = Dictionary(
                uniqueKeysWithValues: entity.attributes.map { ($0.name, "\($0.valueType)") }
            )
            #expect(types["recordIdentifier"] == "UUID", "\(entity.name)")
            #expect(types["createdDate"] == "Date", "\(entity.name)")
        }
    }

    /// A schema version added to the plan and not to the container, or the other way
    /// about, would leave stores that cannot be opened.
    @Test func theBookIsBuiltOnTheLastSchemaOfItsMigrationPlan() throws {
        let container = try BookContainer.make(at: .inMemory, sync: .off)
        let last = try #require(container.migrationPlan?.schemas.last)
        #expect(container.schema == Schema(versionedSchema: last))
    }
}
