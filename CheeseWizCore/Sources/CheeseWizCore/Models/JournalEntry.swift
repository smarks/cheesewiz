import Foundation
import SwiftData

/// One dated note in a batch's journal.
@Model
public final class JournalEntry: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    /// What is stored of `day`.
    private var date: Date = UnsetValue.date
    public var text: String = ""

    public internal(set) var batch: Batch?

    /// Every photo, a hidden one included; a screen asks a `BookSnapshot`.
    @Relationship(deleteRule: .cascade, inverse: \Photo.journalEntry)
    private(set) var photos: [Photo]? = []

    init(day: Day, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        date = day.stored
    }

    public var day: Day {
        get { Day(stored: date) }
        set { date = newValue.stored }
    }

    /// The cheese whose page shows this entry, while its batch is there to show.
    var cheese: Cheese? {
        batch.flatMap { $0.isPresent ? $0.cheese : nil }
    }
}
