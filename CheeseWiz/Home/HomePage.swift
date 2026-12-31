import CheeseWizCore
import SwiftUI

/// The front of the book: the way back to the page last read, what the reader thinks of the
/// cheeses, and what they tasted last.
struct HomePage: View {
    let book: OpenBook
    @State private var search = Search()
    /// Nil until it is measured. Nothing is drawn before that: with a guess, the parts would
    /// be seen to move from one arrangement into another.
    @State private var width: CGFloat?
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // By a measured width, and not inside a `GeometryReader`: see `MediaArea` for what
        // iOS 26 does to a `ForEach` that is made as the page is laid out.
        ScrollView {
            if let width {
                parts(arranged: arrangement(in: width)).pageColumn(upTo: \.widePageWidth)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .searching(with: search, in: book)
        .toolbar { BookBarItems(book: book, search: search) }
        .onChange(of: scenePhase) {
            if scenePhase == .active { book.openHomeAnewOnAnotherDay() }
        }
    }

    private func arrangement(in width: CGFloat) -> HomeArrangement {
        HomeArrangement(width: theme.spacing.widePageRoom(in: width), typeSize: typeSize)
    }

    private func parts(arranged arrangement: HomeArrangement) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
            HomeHeading(book: book, isWide: arrangement.columnCount > 1)
            if book.snapshot.cheeses.isEmpty {
                Text(.contentsEmpty).accessibilityIdentifier("home-empty")
                FirstCheeseButton(book: book)
            } else {
                switch book.homeLists {
                case .success(let lists) where lists.rated.isEmpty:
                    ArrangedHome(arrangement: arrangement) {
                        FirstRatings(
                            book: book, lists: lists, columnCount: arrangement.ratingColumnCount
                        )
                    } others: {
                        HowItWorks()
                    }
                case .success(let lists):
                    ArrangedHome(arrangement: arrangement) {
                        Ratings(
                            book: book, rated: lists.rated,
                            columnCount: arrangement.ratingColumnCount
                        )
                    } others: {
                        LatestTastings(book: book, tastings: lists.latestTastings)
                        if !lists.offers.isEmpty { NotRatedYet(book: book, lists: lists) }
                    }
                case .failure(let trouble):
                    TroubleRow(trouble: trouble) { book.dealWith(trouble) }
                }
            }
        }
    }
}

/// The name of the book, what is in it, and the way to the page last read.
struct HomeHeading: View {
    let book: OpenBook
    let isWide: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        if isWide {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                FlowLayout(spacing: 16) { titleAndCounts }
                    .frame(maxWidth: .infinity, alignment: .leading)
                continueButton
            }
        } else {
            FlowLayout(spacing: 8) {
                titleAndCounts
                continueButton
            }
        }
    }

    @ViewBuilder private var titleAndCounts: some View {
        Text(verbatim: Bundle.main.displayName)
            .font(theme.fonts.title)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("page-title")
        if !book.snapshot.cheeses.isEmpty, case .success(let lists) = book.homeLists {
            counts(of: lists).quietText().accessibilityIdentifier("home-counts")
        }
    }

    @ViewBuilder private var continueButton: some View {
        if let page = book.lastPage {
            Button(action: book.returnToLastPage) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(.homeContinue(page.displayName)).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.forward").quietText().accessibilityHidden(true)
                }
            }
            .buttonStyle(PillButtonStyle())
            .accessibilityIdentifier("continue-button")
        }
    }

    @ViewBuilder private func counts(of lists: HomeLists) -> some View {
        let all = String(localized: .contentsCount(book.snapshot.cheeses.count))
        let cheeses = lists.cheeses
        let counts = LocalizedStringResource.homeCounts(
            all, cheeses.rated.count, cheeses.tastedCount, cheeses.madeCount
        )
        if !lists.rated.isEmpty {
            Text(counts)
        } else if cheeses.rated.isEmpty {
            TextInTurn(shown: .homeCountsNone(all), other: counts)
        } else {
            TextInTurn(shown: counts, other: .homeCountsNone(all))
        }
    }
}
