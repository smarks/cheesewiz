import CheeseWizCore
import SwiftUI

/// One cheese's page, in one column.
struct CheesePage: View {
    let book: OpenBook
    let cheese: Cheese

    @FocusState private var focus: CheesePageField?
    @State private var isAskingToDelete = false
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            page.pageColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .barAtFoot { PageBar(book: book, cheese: cheese) }
        .toolbar { CheesePageToolbar(book: book, focus: $focus) }
        .onAppear {
            guard book.cheeseAwaitingName == cheese else { return }
            focus = .name
            book.nameFieldTookCursor()
        }
        .onChange(of: focus) { book.saveEdits() }
        .alert(
            Text(.deleteTitle(cheese.displayName)),
            isPresented: $isAskingToDelete
        ) {
            Button(.deleteConfirm, role: .destructive) { book.delete(cheese) }
            Button(.deleteCancel, role: .cancel) {}
        } message: {
            Text(.deleteMessage)
        }
    }

    @ViewBuilder private var page: some View {
        let values = CheeseValues(of: cheese, in: book)
        VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
            CheeseHeading(book: book, cheese: cheese, focus: $focus)
            MediaArea(regions: values.regions)
            DescriptionField(book: book, cheese: cheese, focus: $focus)
            AttributeList(rows: values.rows)
            LogCounts(book: book, cheese: cheese)
            PageRule()
            Button(role: .destructive) {
                isAskingToDelete = true
            } label: {
                Text(.pageDelete).touchTarget()
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.colors.accent)
            .accessibilityIdentifier("delete-cheese")
        }
    }
}

enum CheesePageField {
    case name
    case description
}
