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
    let cheeses: [Cheese]
    let columnCount: Int

    var body: some View {
        HomePart(title: .homeRatings) {
        } content: {
            Text(.homeRatingsNone).accessibilityIdentifier("no-ratings")
            EntryColumns(items: cheeses, id: \.id, count: columnCount) { cheese in
                let regions = book.regions(of: cheese).map(\.name)
                let tastings = LocalizedStringResource.countTastings(
                    book.snapshot.tastings(of: cheese).count
                )
                HomeEntry(
                    book: book,
                    cheese: cheese,
                    below: regions.inOneLine,
                    spokenFacts: regions + [String(localized: tastings)],
                    open: { book.open(.tastings(cheese)) },
                    edge: {
                        HStack(spacing: 4) {
                            Text(tastings)
                            Image(systemName: "chevron.forward")
                        }
                        .quietText()
                    }
                )
                .accessibilityIdentifier("cheese-to-rate")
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

/// How many cheeses have no rating, a few of them, and the way to them all.
struct NotRatedYet: View {
    let book: OpenBook
    let lists: HomeLists
    @Environment(\.theme) private var theme

    var body: some View {
        let count = lists.cheeses.notRated.count
        HomePart(title: .homeNotRated(count)) {
            let words = HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(.homeNotRatedAll(count)).multilineTextAlignment(.leading)
                Image(systemName: "chevron.forward").accessibilityHidden(true)
            }
            .font(theme.fonts.caption)
            .foregroundStyle(theme.colors.accent)
            // The room for a finger reaches over the line and the space around it, which
            // would otherwise be farther from this title than from the others.
            words.hidden().overlay {
                Button {
                    book.openContents(atNotRatedOf: lists)
                } label: {
                    words.touchTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("all-not-rated")
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lists.notRatedYet, id: \.cheese.id) { row in
                    CheeseEntry(row: row, regions: book.regionNames(of: row), isLastPage: false) {
                        book.turn(to: row.cheese)
                    }
                }
            }
            if lists.notRatedYet.contains(where: \.isTasted) {
                KeyToMark(mark: .unrated, words: .contentsUnrated)
                    .quietText()
                    // Every entry says it in words.
                    .accessibilityHidden(true)
            }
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
