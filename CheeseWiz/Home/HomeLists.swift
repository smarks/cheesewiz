import CheeseWizCore
import Foundation

/// What Home lists, from one reading of the book. A star pressed on Home changes the book, and
/// what it changed is left out of the lists until Home is opened anew; see `HomeStars`.
struct HomeLists {
    /// One of the newest tastings of the whole book. It has the words in it, and not the
    /// record: a tasting can be deleted on the screen over Home, and if the book could not be
    /// read after that, the list is drawn once more.
    struct LatestTasting: Identifiable {
        let id: UUID
        let cheese: Cheese
        let day: Day
        let rating: StarRating?
        let notes: String
    }

    /// A cheese with stars to press beside it.
    struct Offer {
        let cheese: Cheese
        let tastingCount: Int
        /// The tasting that a star pressed here has added. It is there without its stars too,
        /// when they were taken off again.
        let tastingAdded: UUID?
    }

    /// Of the cheeses not rated yet, how many Home shows. Contents has them all.
    private static let notRatedShown = 3
    private static let latestShown = 5

    /// All of them as they are now, for the counts.
    let cheeses: CheesesByRating
    let rated: [RatedCheese]
    let latestTastings: [LatestTasting]
    /// While nothing is rated they stand in the place of the ratings. After that they are the
    /// first of those not rated: tasted ones, if there are any.
    let offers: [Offer]

    init(of snapshot: BookSnapshot, after stars: HomeStars) throws {
        func offer(_ cheese: Cheese) -> Offer {
            Offer(
                cheese: cheese,
                tastingCount: snapshot.tastings(of: cheese).count,
                tastingAdded: snapshot.tasting(addedTo: cheese, by: stars)?.recordIdentifier
            )
        }
        cheeses = try snapshot.cheesesByRating()
        // One that has come to a rating in another way is no longer offered.
        let kept = stars.offered
            .compactMap { offered in
                snapshot.cheeses.first { $0.recordIdentifier == offered }
            }
            .map(offer)
            .filter { $0.tastingAdded != nil || snapshot.averageRating(of: $0.cheese) == nil }
        let added = kept.filter { $0.tastingAdded != nil }
        rated = cheeses.rated.filter { rated in
            !added.contains { $0.cheese === rated.cheese }
        }
        latestTastings = try snapshot.latestTastings(atMost: Self.latestShown + added.count)
            .filter { tasting in !added.contains { $0.tastingAdded == tasting.recordIdentifier } }
            .prefix(Self.latestShown)
            .compactMap { tasting in
                tasting.cheese.map { cheese in
                    LatestTasting(
                        id: tasting.recordIdentifier,
                        cheese: cheese,
                        day: tasting.day,
                        rating: tasting.rating,
                        notes: tasting.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                }
            }
        if !kept.isEmpty {
            offers = kept
        } else if rated.isEmpty {
            offers = snapshot.cheesesToRateFirst(from: try .bundled()).map(offer)
        } else {
            offers = cheeses.notRated.prefix(Self.notRatedShown).map { offer($0.cheese) }
        }
    }
}

extension OpenBook {
    /// Opens Contents with every cheese in it, A to Z.
    func openAllContents() { openContents(arranged: ContentsArrangement()) }

    func openAtlas() { openContents(arranged: ContentsArrangement(layout: .atlas)) }

    /// Opens Contents grouped by rating, where the cheeses not rated begin: at those tasted,
    /// if there are any.
    func openContents(atNotRatedOf lists: HomeLists) {
        openContents(
            arranged: ContentsArrangement(grouping: .rating),
            at: lists.cheeses.notRated.first?.isTasted == true ? .unrated : ContentsHeading.none
        )
    }
}
