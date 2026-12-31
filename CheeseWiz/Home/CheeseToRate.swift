import CheeseWizCore
import SwiftUI

/// A cheese on Home with stars to press. The cheese itself turns to its page. The stars stand
/// under it on every width: they are too wide to stand beside most names.
struct CheeseToRate: View {
    let book: OpenBook
    let offer: HomeLists.Offer
    @Environment(\.theme) private var theme

    var body: some View {
        let cheese = offer.cheese
        let regions = book.regions(of: cheese).map(\.name)
        let tastings = String(
            localized: offer.tastingCount == 0
                ? .contentsUntasted : .summaryTastings(offer.tastingCount)
        )
        VStack(alignment: .leading, spacing: 0) {
            HomeEntry(
                book: book,
                cheese: cheese,
                below: regions.inOneLine,
                spokenFacts: regions + [tastings],
                open: { book.turn(to: cheese) },
                edge: { Text(tastings).quietText() }
            )
            .accessibilityIdentifier("cheese-to-rate")
            FlowLayout {
                RatingControl(
                    rating: book.starsOnHome(of: cheese), label: .homeRatingOf(cheese.displayName)
                )
                // Its place is kept free, so that nothing moves when it comes.
                if let tasting = offer.tastingAdded {
                    notesButton { book.openNotes(ofTasting: tasting, of: cheese) }
                } else {
                    notesButton {}.hidden()
                }
            }
        }
        .padding(.bottom, theme.spacing.gap)
    }

    private func notesButton(_ open: @escaping () -> Void) -> some View {
        Button(.homeNotesAdd, action: open)
            .buttonStyle(PillButtonStyle())
            .accessibilityLabel(Text(.homeNotesAddOn(offer.cheese.displayName)))
            .accessibilityIdentifier("add-notes")
    }
}

/// One of two texts, with the room that the longer one takes, so that what is under them does
/// not move when a star has one give way to the other.
struct TextInTurn: View {
    let shown: LocalizedStringResource
    let other: LocalizedStringResource

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(other).hidden()
            Text(shown)
        }
    }
}
