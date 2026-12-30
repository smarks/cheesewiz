import CheeseWizCore
import SwiftUI

/// The table of contents: every cheese, A to Z. Choosing one turns to its page.
struct ContentsPage: View {
    let book: OpenBook
    @Environment(\.theme) private var theme

    var body: some View {
        let cheeses = book.snapshot.cheeses
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                Text(.contentsTitle)
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page-title")
                Text(cheeses.isEmpty ? .contentsEmpty : .contentsCount(cheeses.count))
                    .quietText()
                    .accessibilityIdentifier("contents-count")
                if cheeses.isEmpty {
                    Button(.cheeseNew, action: book.addCheese)
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("first-cheese-button")
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(cheeses) { cheese in
                        PageRule()
                        ContentsEntry(cheese: cheese, isLastPage: cheese == book.lastPage) {
                            book.turn(to: cheese)
                        }
                    }
                }
            }
            .pageColumn()
        }
        .toolbar {
            if let cheese = book.lastPage {
                ToolbarItem(placement: .navigation) {
                    WordedBarButton(
                        title: .contentsBack(cheese.displayName),
                        systemImage: "chevron.backward",
                        action: book.returnToLastPage
                    )
                    .accessibilityIdentifier("back-to-page")
                }
            }
            ToolbarItem(placement: .primaryAction) { NewCheeseButton(book: book) }
        }
    }
}

private struct ContentsEntry: View {
    let cheese: Cheese
    /// The page the reader came from, which is in bold.
    let isLastPage: Bool
    let turn: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: turn) {
            Text(cheese.displayName)
                .font(isLastPage ? theme.fonts.bodyStrong : theme.fonts.body)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                .touchTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(cheese.displayName))
        .accessibilityValue(isLastPage ? Text(.contentsLastPage) : Text(verbatim: ""))
        .accessibilityIdentifier("contents-entry")
    }
}
