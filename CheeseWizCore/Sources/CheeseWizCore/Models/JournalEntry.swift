import Foundation
import SwiftData

/// One dated note in a batch's journal.
@Model
public final class JournalEntry: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    public var date: Date = UnsetValue.date
    public var text: String = ""

    public internal(set) var batch: Batch?

    /// Every photo, a hidden one included; a screen asks a `BookSnapshot`.
    @Relationship(deleteRule: .cascade, inverse: \Photo.journalEntry)
    private(set) var photos: [Photo]? = []

    init(date: Date, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.date = date
    }

    /// The cheese whose page shows this entry, while its batch is there to show.
    var cheese: Cheese? {
        batch.flatMap { $0.isPresent ? $0.cheese : nil }
    }
}
