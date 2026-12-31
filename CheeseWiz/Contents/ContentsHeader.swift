import CheeseWizCore
import SwiftUI

/// What the list can be scrolled to, besides its headings.
enum ContentsPart {
    case whole
    /// How many cheeses there are, or why there are none.
    case summary
}

/// What stands above the list or the map and scrolls with it: how many cheeses there are, or
/// why there are none, and what the bar has no room for.
struct ContentsHeader: View {
    let book: OpenBook
    let fit: ContentsFit
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if book.snapshot.cheeses.isEmpty {
                ContentsTitle()
                Text(.contentsEmpty).quietText().accessibilityIdentifier("contents-count")
                FirstCheeseButton(book: book).padding(.top, theme.spacing.gap)
            } else {
                if fit.bar == .fieldOnly {
                    ContentsTitle()
                    ContentsControls(book: book, fit: fit)
                }
                VStack(alignment: .leading, spacing: 4) { summary }.id(ContentsPart.summary)
            }
        }
    }

    @ViewBuilder private var summary: some View {
        switch book.contentsSummary {
        case .success(let summary):
            SummaryOfContents(book: book, summary: summary)
            if let words = summary.wordsForNone {
                Text(words).accessibilityIdentifier("contents-none")
            }
        case .failure:
            // The cheeses could not be read, which a row below says.
            let count = LocalizedStringResource.contentsCount(book.snapshot.cheeses.count)
            SummaryOfContents(book: book, summary: ContentsSummary(words: String(localized: count)))
        }
    }
}

private struct SummaryOfContents: View {
    let book: OpenBook
    let summary: ContentsSummary
    @Environment(\.announcer) private var announcer

    var body: some View {
        FlowLayout(spacing: 8) {
            if let nothing = summary.nothing {
                Text(summary.words)
                    .accessibilityIdentifier("contents-nothing")
                    // Again when the reason is another, but not for every letter typed.
                    .onChange(of: nothing, initial: true) { announcer.say(summary.words) }
            } else {
                Text(summary.words).quietText().accessibilityIdentifier("contents-count")
            }
            Group {
                if summary.offersAllCheeses {
                    Button(.contentsShowAllCheeses) { book.contents.filter = .all }
                        .accessibilityIdentifier("show-all-cheeses")
                }
                if summary.offersToClearSearch {
                    Button(.contentsClearSearch) { book.contents.query = "" }
                        .accessibilityIdentifier("clear-search")
                }
            }
            .buttonStyle(PillButtonStyle())
        }
    }
}

/// Makes the first page of an empty book, beside the words that say it is empty.
struct FirstCheeseButton: View {
    let book: OpenBook

    var body: some View {
        Button(.cheeseNew, action: book.addCheese)
            .buttonStyle(PillButtonStyle())
            .accessibilityIdentifier("first-cheese-button")
    }
}
