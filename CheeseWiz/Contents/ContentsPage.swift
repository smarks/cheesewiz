import CheeseWizCore
import SwiftUI

/// The table of contents: every cheese, under headings or on a map of the world. Choosing
/// one turns to its page.
struct ContentsPage: View {
    let book: OpenBook
    /// Nil until it is measured, and nothing is drawn before that. See `HomePage`.
    @State private var width: CGFloat?
    /// How much larger than usual the words on the bar are.
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 0) {
            if let width {
                let fit = ContentsFit(
                    width: width, isLow: verticalSizeClass == .compact, spacing: theme.spacing,
                    typeSize: typeSize, textScale: textScale
                )
                if !book.snapshot.cheeses.isEmpty { ContentsBar(book: book, fit: fit) }
                switch book.contentsLayout {
                case .list: ContentsList(book: book, fit: fit)
                case .atlas: ContentsAtlas(book: book, fit: fit)
                }
            }
        }
        // As wide as the window whatever is in it. Without a least width it would be as wide as a
        // bar that has not been arranged anew yet, and so that bar would stay.
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .toolbar {
            WaysOut(home: book.openHome, back: book.wayBack)
            ToolbarItem(placement: .primaryAction) { NewCheeseButton(book: book) }
        }
    }
}

/// The cheeses under their headings, then the recipes, then what stands at the foot.
private struct ContentsList: View {
    let book: OpenBook
    let fit: ContentsFit
    /// The heading VoiceOver goes to as soon as it is there.
    @State private var landing: ContentsHeading?
    @AccessibilityFocusState private var spokenHeading: ContentsHeading?
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                    ContentsHeader(book: book, fit: fit)
                    switch book.contentsListing {
                    case .success(let listing): entries(of: listing)
                    case .failure(let trouble):
                        TroubleRow(trouble: trouble) { book.dealWith(trouble) }
                    }
                    ContentsFoot(book: book)
                }
                .pageColumn(upTo: \.widePageWidth)
                .id(ContentsPart.whole)
            }
            .scrollDismissesKeyboard(.immediately)
            // Another list is read from its beginning, wherever the reader was in the last.
            .onChange(of: book.contents) { before, now in
                // Where the menus scroll with the list, what is found would be below them.
                let isTyped = fit.bar == .fieldOnly && now.query != before.query
                reader.scrollTo(isTyped ? ContentsPart.summary : .whole, anchor: .top)
            }
            .onChange(of: book.headingToOpenAt, initial: true) {
                guard let heading = book.headingToOpenAt else { return }
                book.headingToOpenAt = nil
                landing = heading
                reader.scrollTo(heading, anchor: .top)
            }
        }
    }

    private func entries(of listing: ContentsListing) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(listing.groups, id: \.heading) { group in
                heading(group.heading)
                EntryColumns(
                    items: group.rows.map { PlacedRow(row: $0, heading: group.heading) },
                    id: \.id, count: fit.columnCount
                ) { placed in
                    entry(for: placed.row, in: listing)
                }
            }
            if !listing.recipes.isEmpty {
                ContentsHeadingLine(title: String(localized: .contentsRecipes))
                    .padding(.top, theme.spacing.sectionGap)
                EntryColumns(items: listing.recipes, id: \.id, count: fit.columnCount) { recipe in
                    RecipeEntry(recipe: recipe, cheeses: book.snapshot.cheeses(of: recipe)) {
                        book.open(.recipe(recipe))
                    }
                }
            }
        }
    }

    private func entry(for row: ContentsRow, in listing: ContentsListing) -> some View {
        let found = listing.result(for: row.cheese).map {
            SearchWords(result: $0, query: book.contents.query, kinds: book.kinds)
        }
        return CheeseEntry(
            row: row,
            regions: book.regionNames(of: row),
            isLastPage: row.cheese == book.lastPage,
            matched: found?.matchedOutOfSight
        ) {
            book.turn(to: row.cheese)
        }
    }

    private func heading(_ heading: ContentsHeading) -> some View {
        ContentsHeadingLine(title: book.contents.grouping.title(of: heading))
            .padding(.top, theme.spacing.sectionGap)
            .accessibilityFocused($spokenHeading, equals: heading)
            .onChange(of: landing == heading, initial: true) {
                guard landing == heading else { return }
                landing = nil
                spokenHeading = heading
            }
    }
}

/// A cheese under one of its headings. A lazy stack draws one view for each identifier, so
/// the cheese's own would leave its second heading empty.
private struct PlacedRow: Identifiable {
    struct ID: Hashable {
        let cheese: Cheese.ID
        let heading: ContentsHeading
    }

    let row: ContentsRow
    let heading: ContentsHeading
    var id: ID { ID(cheese: row.cheese.id, heading: heading) }
}

/// The same cheeses on a map of the world, between the top of Contents and its foot.
private struct ContentsAtlas: View {
    let book: OpenBook
    let fit: ContentsFit
    @State private var headerHeight: CGFloat = 0
    @State private var footHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ContentsHeader(book: book, fit: fit)
                    .pageColumn(upTo: \.widePageWidth)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                switch book.atlas {
                // Without a cheese to show, the words in the header say why.
                case .success where findsNothing: EmptyView()
                case .success(let atlas):
                    AtlasMap(
                        pins: atlas.pins,
                        unplaced: atlas.unplaced,
                        cheesesWithoutRegion: atlas.cheesesWithoutRegion,
                        choose: turnToCheese
                    )
                    // The room the header and the foot leave. In large text that is too
                    // little for a map, and the page scrolls.
                    .containerRelativeFrame(.vertical) { room, _ in
                        max(room - headerHeight - footHeight, room * 0.6)
                    }
                case .failure(let trouble):
                    TroubleRow(trouble: trouble) { book.dealWith(trouble) }
                }
                ContentsFoot(book: book)
                    .pageColumn(upTo: \.widePageWidth)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { footHeight = $0 }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.immediately)
    }

    private var findsNothing: Bool {
        guard case .success(let summary) = book.contentsSummary else { return false }
        return summary.nothing != nil
    }

    private func turnToCheese(withIdentifier identifier: UUID) {
        let cheese = book.snapshot.cheeses.first { $0.recordIdentifier == identifier }
        if let cheese { book.turn(to: cheese) }
    }
}
