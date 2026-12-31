import CheeseWizCore
import Foundation

/// What Home lists, from one reading of the book. The lists stay as they are until the book
/// is read again, after its next change, and no change is made on Home itself.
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

    /// Of the cheeses not rated yet, how many Home shows. Contents has them all.
    private static let notRatedShown = 3
    private static let latestShown = 5

    let cheeses: CheesesByRating
    let latestTastings: [LatestTasting]
    /// What stands in the place of the ratings until there is one.
    let toRateFirst: [Cheese]

    init(of snapshot: BookSnapshot) throws {
        cheeses = try snapshot.cheesesByRating()
        let latest = try snapshot.latestTastings(atMost: Self.latestShown)
        latestTastings = latest.compactMap { tasting in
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
        toRateFirst =
            cheeses.rated.isEmpty
            ? snapshot.cheesesToRateFirst(from: try .bundled()) : []
    }

    /// The first of those not rated: tasted ones, if there are any.
    var notRatedYet: [ContentsRow] { Array(cheeses.notRated.prefix(Self.notRatedShown)) }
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
