import Foundation
import SwiftData

/// One make of a cheese, with its journal. Aging is worked out from `madeOn` and
/// `openedOn`, not stored.
@Model
public final class Batch: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    public var madeOn: Date = UnsetValue.date
    public var milkSource: String = ""
    /// The stars of `verdictRating`. Stored as a number, which CloudKit keeps as it is.
    private var verdictStars: Int?
    public var verdictNotes: String = ""
    /// Nil while the batch is unopened.
    public var openedOn: Date?

    /// Folding moves a batch from a duplicate cheese to its keeper.
    public internal(set) var cheese: Cheese?
    /// The make recipe that was followed, if one was, whether or not it is still in the
    /// book; a screen asks a `BookSnapshot`.
    var recipe: Recipe?

    /// Every entry, one that has not arrived included; a screen asks a `BookSnapshot`.
    @Relationship(deleteRule: .cascade, inverse: \JournalEntry.batch)
    private(set) var journalEntries: [JournalEntry]? = []

    init(madeOn: Date, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.madeOn = madeOn
    }

    /// Nil for a batch with no verdict yet.
    public var verdictRating: StarRating? {
        get { verdictStars.flatMap(StarRating.init(rawValue:)) }
        set { verdictStars = newValue?.rawValue }
    }
}
