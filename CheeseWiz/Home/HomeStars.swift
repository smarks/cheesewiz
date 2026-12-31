import CheeseWizCore
import SwiftUI

/// The stars pressed on Home since it was opened. Home keeps to them until it is opened anew:
/// a cheese that is rated there stays in its row, and the lists around it stay as they are,
/// so that nothing moves away from under the finger.
///
/// It goes by identifiers, because a tasting can be deleted on the screen over Home, and a
/// record that is gone cannot be read.
struct HomeStars: Equatable {
    /// The day Home was opened. A star is for a tasting of today, so Home that is still open
    /// on another day is opened anew.
    var day = Day.today
    /// The cheeses that had stars beside them when one was pressed last, in their order. Empty
    /// until then.
    fileprivate(set) var offered: [UUID] = []
    /// The tasting that the first star has added, by the cheese it is of.
    fileprivate(set) var tastings: [UUID: UUID] = [:]
}

extension OpenBook {
    var homeLists: Result<HomeLists, Trouble> { reading.homeLists(after: homeStars) }

    /// What the stars beside a cheese on Home are bound to: the tasting they have added.
    func starsOnHome(of cheese: Cheese) -> Binding<StarRating?> {
        Binding { self.tastingAddedOnHome(to: cheese)?.rating } set: {
            self.rateOnHome(cheese, $0)
        }
    }

    /// The first star adds a tasting dated today, and every one after it changes that. The
    /// tasting is looked for at each press and not when the row is drawn: a second press can
    /// come before the row is drawn again. One deleted meanwhile is not found, and the next
    /// star adds another. A tasting of today that says nothing yet is used and not added to:
    /// it can be one whose stars were taken off before Home was opened anew.
    private func rateOnHome(_ cheese: Cheese, _ rating: StarRating?) {
        openHomeAnewOnAnotherDay()
        // A cheese deleted meanwhile has no row any more, and its tastings are left alone.
        guard case .success(let lists) = homeLists,
            lists.offers.contains(where: { $0.cheese === cheese })
        else { return }
        let rated = change { book in
            var tasting = tastingAddedOnHome(to: cheese)
            // VoiceOver can turn the stars down when there are none.
            if tasting == nil, rating != nil {
                tasting =
                    try snapshot.tastings(of: cheese).first { $0.day == .today && $0.isBlank }
                    ?? book.addTasting(to: cheese)
            }
            tasting?.rating = rating
            return tasting?.recordIdentifier
        }
        guard case .some(.some(let tasting)) = rated else { return }
        homeStars.offered = lists.offers.map(\.cheese.recordIdentifier)
        homeStars.tastings[cheese.recordIdentifier] = tasting
    }

    func openHomeAnewOnAnotherDay() {
        if homeStars.day != .today { homeStars = HomeStars() }
    }

    private func tastingAddedOnHome(to cheese: Cheese) -> Tasting? {
        snapshot.tasting(addedTo: cheese, by: homeStars)
    }

    /// Opens the tastings of a cheese with the cursor in the notes of one of them.
    func openNotes(ofTasting tasting: UUID, of cheese: Cheese) {
        open(.tastings(cheese))
        tastingAwaitingNotes = tasting
    }
}

extension BookSnapshot {
    /// The tasting that a star pressed on Home has added to a cheese, if it is still there.
    func tasting(addedTo cheese: Cheese, by stars: HomeStars) -> Tasting? {
        stars.tastings[cheese.recordIdentifier].flatMap { added in
            tastings(of: cheese).first { $0.recordIdentifier == added }
        }
    }
}
