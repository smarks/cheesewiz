import Foundation
import SwiftData

/// What every record in the book carries: an identifier and a created date, both set once,
/// when the record is made. Folding picks which of two duplicates to keep by them, so they
/// have to read the same on every device; neither has a setter outside its own model.
protocol BookRecord: PersistentModel {
    var recordIdentifier: UUID { get }
    var createdDate: Date { get }
}

extension BookRecord {
    /// False for a record that still shows a schema default where its own identifier or
    /// date should be. Such a record is not in the book yet: it is not shown, it cannot
    /// be removed, and it is never a keeper.
    var hasArrived: Bool {
        recordIdentifier != UnsetValue.identifier && createdDate != UnsetValue.date
    }

    /// Whether a record reached through a relationship is there to show: it has arrived,
    /// and it has not been destroyed by a change that is still to be saved. A fetch
    /// leaves a destroyed record out by itself; a relationship holds it until the save.
    var isPresent: Bool {
        !isDeleted && hasArrived
    }
}

/// A record that a `Removal` can name: a cheese, a recipe, an attribute value or a photo.
protocol Removable: BookRecord {
    /// Set at seeding; nil on a record the reader made.
    var starterKey: String? { get }
}

extension Removable {
    /// The one place that chooses how a removal names a record. Starter content goes by
    /// its starter key, which covers every copy of it, wherever seeded; anything else
    /// goes by its record identifier.
    var removalTarget: RemovalTarget {
        if let starterKey {
            .starter(StarterKey(stored: starterKey))
        } else {
            .record(recordIdentifier)
        }
    }
}

/// A record that can be a duplicate folded into another: a cheese or an attribute value.
protocol Foldable: Removable {
    var mergedIntoIdentifier: UUID? { get }
    /// Whether the two can be duplicates at all. A merged-into mark between two that
    /// cannot is ignored.
    func canFold(into other: Self) -> Bool
}

/// The defaults of stored values that have no natural one.
///
/// CloudKit asks every stored value that is not optional for a default. A default belongs
/// to the schema, not to a record, so `UUID()` or `.now` there would give one shared value
/// to every record that lacked its own. These are fixed values that no real record has;
/// each model's initializer replaces them.
enum UnsetValue {
    static let identifier = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    static let date = Date.distantPast
}
