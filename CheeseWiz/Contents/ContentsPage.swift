import CheeseWizCore
import SwiftUI

/// The table of contents: every cheese, under headings or on a map of the world. Choosing
/// one turns to its page.
struct ContentsPage: View {
    let book: OpenBook
    @State private var width = CGFloat.infinity
    /// What Home, New cheese and the space around them take of an iPhone's bar.
    private let widthBesideBack: CGFloat = 180

    var body: some View {
        Group {
            switch book.contentsLayout {
            case .list: ContentsList(book: book)
            case .atlas: ContentsAtlas(book: book)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .toolbar {
            ToolbarItem(placement: .navigation) { HomeButton(book: book) }
            if let cheese = book.lastPage {
                ToolbarItem(placement: .navigation) {
                    WordedBarButton(
                        title: .contentsBack(cheese.displayName),
                        systemImage: "chevron.backward",
                        // iOS would put Home in a menu to make room for a long name.
                        greatestWidth: max(width - widthBesideBack, 0),
                        action: book.returnToLastPage
                    )
                    .accessibilityIdentifier("back-to-page")
                }
            }
            ToolbarItem(placement: .primaryAction) { NewCheeseButton(book: book) }
        }
    }
}

/// The cheeses under their headings, then the recipes, then what stands at the foot.
private struct ContentsList: View {
    let book: OpenBook
    /// The heading VoiceOver goes to as soon as it is there.
    @State private var landing: ContentsHeading?
    @AccessibilityFocusState private var spokenHeading: ContentsHeading?
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                    ContentsHeader(book: book)
                    switch book.contentsGroups {
                    case .success(let groups): entries(under: groups)
                    case .failure(let trouble):
                        TroubleRow(trouble: trouble) { book.dealWith(trouble) }
                    }
                    ContentsFoot(book: book)
                }
                .pageColumn()
            }
            .onChange(of: book.headingToOpenAt, initial: true) {
                guard let heading = book.headingToOpenAt else { return }
                book.headingToOpenAt = nil
                landing = heading
                reader.scrollTo(heading, anchor: .top)
            }
        }
    }

    private func entries(under groups: [ContentsGroup]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(groups, id: \.heading) { group in
                heading(group.heading)
                ForEach(group.rows.map { PlacedRow(row: $0, heading: group.heading) }) { placed in
                    CheeseEntry(
                        row: placed.row,
                        regions: book.regionNames(of: placed.row),
                        isLastPage: placed.row.cheese == book.lastPage
                    ) {
                        book.turn(to: placed.row.cheese)
                    }
                }
            }
            if !book.snapshot.recipes.isEmpty {
                ContentsHeadingLine(title: String(localized: .contentsRecipes))
                    .padding(.top, theme.spacing.sectionGap)
            }
            ForEach(book.snapshot.recipes) { recipe in
                RecipeEntry(recipe: recipe, cheeses: book.snapshot.cheeses(of: recipe)) {
                    book.open(.recipe(recipe))
                }
            }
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
    @State private var headerHeight: CGFloat = 0
    @State private var footHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ContentsHeader(book: book)
                    .pageColumn()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
                switch book.atlas {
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
                    .pageColumn()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { footHeight = $0 }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func turnToCheese(withIdentifier identifier: UUID) {
        let cheese = book.snapshot.cheeses.first { $0.recordIdentifier == identifier }
        if let cheese { book.turn(to: cheese) }
    }
}
