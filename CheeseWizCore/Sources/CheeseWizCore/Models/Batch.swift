import Foundation
import SwiftData

/// One make of a cheese, with its journal. Aging is worked out from `dayMade` and
/// `dayOpened`, not stored.
@Model
public final class Batch: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    /// What is stored of `dayMade`.
    private var madeOn: Date = UnsetValue.date
    public var milkSource: String = ""
    /// The stars of `verdictRating`. Stored as a number, which CloudKit keeps as it is.
    private var verdictStars: Int?
    public var verdictNotes: String = ""
    /// What is stored of `dayOpened`.
    private var openedOn: Date?

    /// Folding moves a batch from a duplicate cheese to its keeper.
    public internal(set) var cheese: Cheese?
    /// The make recipe that was followed, if one was, whether or not it is still in the
    /// book; a screen asks a `BookSnapshot`.
    var recipe: Recipe?

    /// Every entry, one that has not arrived included; a screen asks a `BookSnapshot`.
    @Relationship(deleteRule: .cascade, inverse: \JournalEntry.batch)
    private(set) var journalEntries: [JournalEntry]? = []

    init(madeOn day: Day, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        madeOn = day.stored
    }

    public var dayMade: Day {
        get { Day(stored: madeOn) }
        set { madeOn = newValue.stored }
    }

    /// Nil while the batch is unopened.
    public var dayOpened: Day? {
        get { openedOn.map(Day.init(stored:)) }
        set { openedOn = newValue?.stored }
    }

    /// Nil for a batch with no verdict yet.
    public var verdictRating: StarRating? {
        get { verdictStars.flatMap(StarRating.init(rawValue:)) }
        set { verdictStars = newValue?.rawValue }
    }
}
