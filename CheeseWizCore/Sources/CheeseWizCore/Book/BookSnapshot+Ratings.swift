import Foundation
import SwiftData

/// A cheese with at least one rated tasting.
public struct RatedCheese {
    public let cheese: Cheese
    public let averageRating: AverageRating
    /// Every tasting, the ones not rated included.
    public let tastingCount: Int
    /// The day of the latest tasting, rated or not.
    public let lastTasted: Day

    /// Nil for a cheese with no rating.
    init?(_ row: ContentsRow) {
        guard let averageRating = row.averageRating, let lastTasted = row.lastTasted else {
            return nil
        }
        cheese = row.cheese
        self.averageRating = averageRating
        tastingCount = row.tastingCount
        self.lastTasted = lastTasted
    }
}

/// The cheeses of the book by what the reader thinks of them. Each is in one of the lists.
public struct CheesesByRating {
    /// The best first, in the order of Contents grouped by rating.
    public let rated: [RatedCheese]
    /// Those tasted first, the latest tasted before the others, and then those not tasted, in
    /// page order.
    public let notRated: [ContentsRow]
    /// How many have at least one tasting, rated or not.
    public let tastedCount: Int
    /// How many have at least one batch.
    public let madeCount: Int
}

extension BookSnapshot {
    /// The cheeses of the book, rated and not rated, for Home.
    public func cheesesByRating() throws -> CheesesByRating {
        let rows = ContentsRow.bestFirst(try contentsRows())
        return CheesesByRating(
            rated: rows.compactMap(RatedCheese.init),
            notRated: rows.filter { $0.averageRating == nil },
            tastedCount: rows.count(where: \.isTasted),
            madeCount: rows.count(where: \.isMade)
        )
    }

    /// The pages offered to a reader who has rated nothing, as many as the list has: first the
    /// cheeses the reader added, in page order, then those of the list, and where these are
    /// too few, the first of the other pages.
    public func cheesesToRateFirst(from familiar: FamiliarCheeses) -> [Cheese] {
        let added = cheeses.filter { $0.starterKey == nil }
        let listed = familiar.keys.compactMap { key in
            cheeses.first { $0.starterKey == key.text }
        }
        var seen = Set<ObjectIdentifier>()
        return Array(
            (added + listed + cheeses).filter { seen.insert(ObjectIdentifier($0)).inserted }
                .prefix(familiar.keys.count)
        )
    }

    /// The newest tastings on the pages of the book, the newest first.
    public func latestTastings(atMost count: Int) throws -> [Tasting] {
        let onPages = try context.fetch(FetchDescriptor<Tasting>()).filter { tasting in
            tasting.cheese.flatMap(pageNumber) != nil
        }
        return Array(LogOrder.newestFirst(onPages, dated: \.day).prefix(count))
    }
}
