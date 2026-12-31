import CheeseWizCore
import SwiftUI

/// Every rated cheese, the best first. Pressing one turns to its page.
struct Ratings: View {
    let book: OpenBook
    let rated: [RatedCheese]
    let columnCount: Int

    var body: some View {
        HomePart(title: .homeRatings) {
            Text(columnCount == 1 ? .homeRatingsOrder : .homeRatingsOrderExplained).quietText()
        } content: {
            EntryColumns(items: rated, id: \.cheese.id, count: columnCount) { rated in
                RatedEntry(book: book, rated: rated)
            }
        }
    }
}

struct RatedEntry: View {
    let book: OpenBook
    let rated: RatedCheese

    var body: some View {
        let tastings = String(localized: .summaryTastings(rated.tastingCount))
        let day = rated.lastTasted.formattedBriefly()
        HomeEntry(
            book: book,
            cheese: rated.cheese,
            below: String(localized: .homeTastingsAndDay(tastings, day)),
            spokenFacts: [
                String(localized: .summaryRating(rated.averageRating.stars.formatted())),
                tastings, String(localized: .homeLastTasted(day)),
            ],
            open: { book.turn(to: rated.cheese) },
            edge: { StarRow(rating: rated.averageRating).inAList() }
        )
        .accessibilityIdentifier("rated-cheese")
    }
}

/// What stands in the place of the ratings while there is none: the way to a first one.
struct FirstRatings: View {
    let book: OpenBook
    let lists: HomeLists
    let columnCount: Int

    var body: some View {
        HomePart(title: .homeRatings) {
        } content: {
            // Once a star is pressed, the first words are no longer true.
            let isRated = !lists.cheeses.rated.isEmpty
            TextInTurn(
                shown: isRated ? .homeRatingsGiven : .homeRatingsNone,
                other: isRated ? .homeRatingsNone : .homeRatingsGiven
            )
            .accessibilityIdentifier("no-ratings")
            EntryColumns(items: lists.offers, id: \.cheese.id, count: columnCount) { offer in
                CheeseToRate(book: book, offer: offer)
            }
            FlowLayout {
                Button(
                    .homeBrowseAll(book.snapshot.cheeses.count), action: book.openAllContents
                )
                .accessibilityIdentifier("browse-all")
                Button(.homeAtlas, action: book.openAtlas).accessibilityIdentifier("open-atlas")
            }
            .buttonStyle(PillButtonStyle())
        }
    }
}

/// The newest tastings of the whole book. Pressing one opens the tastings of its cheese.
struct LatestTastings: View {
    let book: OpenBook
    let tastings: [HomeLists.LatestTasting]
    @Environment(\.theme) private var theme

    var body: some View {
        HomePart(title: .homeLatest) {
        } content: {
            ForEach(tastings) { tasting in
                Button {
                    book.open(.tastings(tasting.cheese))
                } label: {
                    words(of: tasting)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(tasting.cheese.displayName))
                .accessibilityValue(Text(spokenFacts(of: tasting).inOneLine))
                .accessibilityIdentifier("latest-tasting")
            }
        }
    }

    private func words(of tasting: HomeLists.LatestTasting) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FlowLayout {
                Text(tasting.day.formattedBriefly()).font(theme.fonts.bodyStrong)
                Text(tasting.cheese.displayName)
                if let rating = tasting.rating {
                    StarRow(rating: rating).inAList()
                } else {
                    Text(.ratingNone).quietText()
                }
            }
            if !tasting.notes.isEmpty { Text(tasting.notes).quietText().lineLimit(2) }
        }
        .multilineTextAlignment(.leading)
        .padding(theme.spacing.gap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .touchTarget()
        .fieldOutline()
    }

    private func spokenFacts(of tasting: HomeLists.LatestTasting) -> [String] {
        let rating = tasting.rating.map {
            LocalizedStringResource.summaryRating($0.rawValue.formatted())
        }
        return [
            tasting.day.formattedBriefly(), String(localized: rating ?? .ratingNone), tasting.notes,
        ].filter { !$0.isEmpty }
    }
}

/// How many cheeses have no rating, a few of them with stars to press, and the way to them
/// all.
struct NotRatedYet: View {
    let book: OpenBook
    let lists: HomeLists
    @Environment(\.theme) private var theme

    var body: some View {
        let count = lists.cheeses.notRated.count
        HomePart(title: .homeNotRated(count)) {
            // The last of them can have been given its stars here. The room stays, or the
            // stars would move from under the finger where the way stands on a line of its own.
            wayToThemAll(count)
                .opacity(count > 0 ? 1 : 0)
                .disabled(count == 0)
                .accessibilityHidden(count == 0)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lists.offers, id: \.cheese.id) { offer in
                    CheeseToRate(book: book, offer: offer)
                }
            }
            Text(.homeNotRatedStars).quietText()
        }
    }

    private func wayToThemAll(_ count: Int) -> some View {
        let words = HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(.homeNotRatedAll(count)).multilineTextAlignment(.leading)
            Image(systemName: "chevron.forward").accessibilityHidden(true)
        }
        .font(theme.fonts.caption)
        .foregroundStyle(theme.colors.accent)
        // The room for a finger reaches over the line and the space around it, which would
        // otherwise be farther from this title than from the others.
        return words.hidden().overlay {
            Button {
                book.openContents(atNotRatedOf: lists)
            } label: {
                words.touchTarget()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("all-not-rated")
        }
    }
}

struct HowItWorks: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HomePart(title: .homeHow) {
        } content: {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                Text(.homeHowPages)
                Text(.homeHowRatings)
                Text(.homeHowCheeses)
            }
        }
    }
}

/// A part of Home: its title over a line, with what stands at the other end of it, and what is
/// in it.
private struct HomePart<Beside: View, Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let beside: Beside
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            VStack(alignment: .leading, spacing: 2) {
                RowOrStack(spacing: theme.spacing.gap) {
                    Text(title)
                        .font(theme.fonts.heading)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("home-part")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    beside
                }
                PageRule()
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
