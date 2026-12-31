import CheeseWizCore
import SwiftUI

/// The top of Contents: its title, how many cheeses it shows, and how they are arranged.
struct ContentsHeader: View {
    let book: OpenBook
    @Environment(\.theme) private var theme

    var body: some View {
        let isEmpty = book.snapshot.cheeses.isEmpty
        VStack(alignment: .leading, spacing: 4) {
            FlowLayout(spacing: 16) {
                Text(.contentsTitle)
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page-title")
                if !isEmpty {
                    ChoicePills(
                        title: .contentsLayout,
                        choices: ContentsArrangement.Layout.allCases,
                        chosen: book.contents.layout,
                        name: \.title
                    ) { book.contents.layout = $0 }
                }
            }
            Text(isEmpty ? .contentsEmpty : count)
                .quietText()
                .accessibilityIdentifier("contents-count")
            if isEmpty {
                FirstCheeseButton(book: book).padding(.top, theme.spacing.gap)
            } else {
                // The Atlas is by region, whatever the list is grouped by.
                if book.contents.layout == .list {
                    ChoicePills(
                        title: .contentsGroupBy,
                        showsTitle: true,
                        choices: ContentsGrouping.all(of: book.kinds),
                        chosen: book.contents.grouping,
                        name: \.title
                    ) { book.contents.grouping = $0 }
                }
                ChoicePills(
                    title: .contentsShow,
                    showsTitle: true,
                    choices: ContentsFilter.allCases,
                    chosen: book.contents.filter,
                    name: \.title
                ) { book.contents.filter = $0 }
                if shownCount == 0, let words = book.contents.filter.emptyWords {
                    Text(words).accessibilityIdentifier("contents-none")
                }
            }
        }
    }

    private var count: LocalizedStringResource {
        let all = book.snapshot.cheeses.count
        // Nil when the cheeses could not be read, which a row below then says.
        guard book.contents.filter != .all, let shownCount else { return .contentsCount(all) }
        return .contentsCountShown(shownCount, all)
    }

    /// A cheese under two headings is one cheese.
    private var shownCount: Int? {
        switch book.contentsGroups {
        case .success(let groups): Set(groups.flatMap(\.rows).map(\.cheese)).count
        case .failure: nil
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
