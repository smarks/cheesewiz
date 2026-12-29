import Foundation
import SwiftData

/// One entry in a cheese's tasting log.
@Model
public final class Tasting: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    public var date: Date = UnsetValue.date
    /// The stars of `rating`. Stored as a number, which CloudKit keeps as it is.
    private var ratingStars: Int?
    public var whereBought: String = ""
    public var notes: String = ""

    /// Folding moves a tasting from a duplicate cheese to its keeper.
    public internal(set) var cheese: Cheese?

    /// Every photo, a hidden one included; a screen asks a `BookSnapshot`.
    @Relationship(deleteRule: .cascade, inverse: \Photo.tasting)
    private(set) var photos: [Photo]? = []

    init(date: Date, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.date = date
    }

    /// Nil for a tasting that was not rated.
    public var rating: StarRating? {
        get { ratingStars.flatMap(StarRating.init(rawValue:)) }
        set { ratingStars = newValue?.rawValue }
    }
}
