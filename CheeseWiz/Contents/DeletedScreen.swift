import CheeseWizCore
import SwiftUI

/// Deleted cheeses and recipes, to restore or to destroy.
struct DeletedScreen: View {
    let book: OpenBook
    @State private var question: Question?
    @Environment(\.theme) private var theme

    var body: some View {
        let pages = book.reading.deletedPages
        ScrollView {
            LazyVStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                Text(.deletedTitle)
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page-title")
                if pages.isEmpty {
                    Text(.deletedNone).accessibilityIdentifier("deleted-none")
                } else {
                    section(.deletedCheeses, pages.filter { !$0.isRecipe })
                    section(.contentsRecipes, pages.filter(\.isRecipe))
                    PageRule()
                    Button(.deletedDestroyAll) { ask(.everything(book.snapshot)) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("destroy-all")
                }
            }
            .pageColumn()
        }
        .asks($question)
        #if os(macOS)
            .navigationTitle(Text(.deletedTitle))
            .toolbar(removing: .title)
        #endif
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringResource, _ pages: [DeletedPage]) -> some View {
        if !pages.isEmpty {
            ContentsHeadingLine(title: String(localized: title))
            ForEach(pages) { page in
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.name).accessibilityIdentifier("deleted-page")
                    FlowLayout {
                        Button(.deletedRestore) { restore(page) }
                            .accessibilityLabel(Text(.deletedRestoreSpoken(page.name)))
                            .accessibilityIdentifier("restore")
                        Button(.deletedDestroy) { ask(.page(page)) }
                            .accessibilityLabel(Text(.deletedDestroySpoken(page.name)))
                            .accessibilityIdentifier("destroy")
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
        }
    }

    private func restore(_ page: DeletedPage) {
        #if os(macOS)
            // The first click of a double click moves the rows up, and the second falls on the
            // button of the page below.
            if let click = NSApp.currentEvent, click.type == .leftMouseUp, click.clickCount > 1 {
                return
            }
        #endif
        book.restore(page)
    }

    private func ask(_ deletion: PermanentDeletion) {
        question = Question(
            title: deletion.question,
            message: deletion.warning,
            confirm: .deletedConfirm
        ) {
            book.carryOut(deletion)
        }
    }
}

extension PermanentDeletion {
    var question: LocalizedStringResource {
        switch self {
        case .page(let page): .deletedAskPage(page.name)
        case .everything: .deletedAskAll
        }
    }

    var warning: LocalizedStringResource {
        switch self {
        case .page(let page): page.isRecipe ? .deletedWarningRecipe : .deletedWarningCheese
        case .everything(let shown): .deletedWarningAll(shown.deletedCount)
        }
    }
}
