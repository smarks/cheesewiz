import Foundation
import SwiftData

/// One entry in a cheese's tasting log.
@Model
public final class Tasting: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    /// What is stored of `day`.
    private var date: Date = UnsetValue.date
    /// The stars of `rating`. Stored as a number, which CloudKit keeps as it is.
    private var ratingStars: Int?
    public var whereBought: String = ""
    public var notes: String = ""

    /// Folding moves a tasting from a duplicate cheese to its keeper.
    public internal(set) var cheese: Cheese?

    /// Every photo, a hidden one included; a screen asks a `BookSnapshot`.
    @Relationship(deleteRule: .cascade, inverse: \Photo.tasting)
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

    /// Nil for a tasting that was not rated.
    public var rating: StarRating? {
        get { ratingStars.flatMap(StarRating.init(rawValue:)) }
        set { ratingStars = newValue?.rawValue }
    }

    /// Whether it says no more than its day.
    public var isBlank: Bool {
        rating == nil && whereBought.isEmpty && notes.isEmpty && (photos ?? []).isEmpty
    }
}
