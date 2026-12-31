import CheeseWizCore
import SwiftUI

/// The bar of Contents, which stays in sight while the list scrolls: the search field, and how
/// the list is arranged.
struct ContentsBar: View {
    let book: OpenBook
    let fit: ContentsFit
    @FocusState private var isFieldFocused: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        let isOneLine = fit.bar == .oneLine
        // One layout that changes, and not two views, or the field would lose the cursor when
        // the device is turned.
        let layout =
            isOneLine
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        VStack(spacing: 0) {
            layout {
                // The field takes what the others leave, and the title would give way to it.
                if fit.bar != .fieldOnly { ContentsTitle().fixedSize() }
                field
                    .frame(minWidth: isOneLine ? 180 : nil, maxWidth: isOneLine ? 360 : .infinity)
                    .layoutPriority(1)
                if fit.bar != .fieldOnly { ContentsControls(book: book, fit: fit) }
            }
            .padding(.horizontal, theme.spacing.pageMargin.width)
            .padding(.top, 4)
            .padding(.bottom, fit.bar == .stacked ? 0 : theme.spacing.gap)
            .frame(maxWidth: theme.spacing.widePageWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            PageRule()
        }
    }

    private var field: some View {
        @Bindable var book = book
        return SearchField(
            query: $book.contents.query, focus: $isFieldFocused, prompt: .contentsSearchPrompt
        )
        .onChange(of: isFieldFocused) {
            if isFieldFocused { book.reading.prepareSearch() }
        }
        // Or the cursor comes back when the reader does.
        .onChange(of: book.screens.count) { isFieldFocused = false }
        .onKeyPress(.escape) {
            if book.contents.query.isEmpty { return .ignored }
            book.contents.query = ""
            return .handled
        }
    }
}

struct ContentsTitle: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Text(.contentsTitle)
            .font(theme.fonts.title)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("page-title")
    }
}

/// What the list is grouped by, which cheeses it shows, and whether it is a list or a map.
struct ContentsControls: View {
    let book: OpenBook
    let fit: ContentsFit
    @Environment(\.theme) private var theme

    var body: some View {
        // In large text each needs the whole width.
        let isStacked = fit.bar == .fieldOnly
        let layout =
            isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 6))
        layout {
            // In one line it is the search field that gives way.
            menus.fixedSize(horizontal: fit.bar == .oneLine, vertical: false)
                .frame(maxWidth: .infinity, alignment: .leading)
            ChoicePills(
                title: .contentsLayout,
                choices: ContentsArrangement.Layout.allCases,
                chosen: book.contents.layout,
                name: \.title
            ) { book.contents.layout = $0 }
            .fixedSize(horizontal: !isStacked, vertical: false)
        }
    }

    private var menus: some View {
        @Bindable var book = book
        let (grouping, filter) = (book.contents.grouping, book.contents.filter)
        return FlowLayout {
            // The Atlas is by region, whatever the list is grouped by.
            if book.contents.layout == .list {
                ChoiceMenu(
                    choices: ContentsGrouping.all(of: book.kinds),
                    chosen: $book.contents.grouping,
                    name: \.title,
                    title: .contentsGroupBy(String(localized: grouping.title)),
                    showsWholeTitle: fit.namesMenus
                )
                .accessibilityIdentifier("contents-group-by")
            }
            ChoiceMenu(
                choices: ContentsFilter.allCases,
                chosen: $book.contents.filter,
                name: \.title,
                title: .contentsShow(String(localized: filter.title)),
                showsWholeTitle: fit.namesMenus
            )
            .accessibilityIdentifier("contents-show")
        }
        .font(theme.fonts.caption)
    }
}
