import CheeseWizCore
import SwiftUI

/// One cheese's page, in one column.
struct CheesePage: View {
    let book: OpenBook
    let cheese: Cheese

    @FocusState private var focus: CheesePageField?
    @State private var question: Question?
    @State private var search = Search()
    @State private var checkMarkInBar = CheckMarkInBar()
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            page.pageColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .modifier(TagTypingInSight(book: book, isTyping: focus == .tags))
        .barAtFoot { PageBar(book: book, cheese: cheese) }
        .searching(with: search, in: book)
        .onPreferenceChange(CheckMarkInSight.self) { checkMarkInBar.fieldHasItsOwnInSight = $0 }
        .toolbar {
            CheesePageToolbar(
                book: book, search: search, focus: $focus,
                hasCheckMark: checkMarkInBar.isNeeded(by: focus)
            )
        }
        .putCursor(in: .name, of: $focus, when: book.cheeseAwaitingName == cheese)
        .onChange(of: focus) { _, field in
            if field != nil { book.fieldTookCursor() }
            switch field {
            case nil, .tags: book.saveRecords()
            case .name, .description: book.saveEdits()
            }
        }
        .endsTyping(in: $focus, whenAScreenOpensIn: book)
        .asks($question)
    }

    @ViewBuilder private var page: some View {
        let values = CheeseValues(of: cheese, in: book)
        VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
            CheeseHeading(book: book, cheese: cheese, focus: $focus)
            MediaArea(book: book, cheese: cheese)
            DescriptionField(book: book, cheese: cheese, focus: $focus)
            AttributeList(book: book, cheese: cheese, rows: values.rows, focus: $focus)
            LogCounts(book: book, cheese: cheese)
            PageRule()
            Button(role: .destructive) {
                question = Question(
                    title: .deleteTitle(cheese.displayName),
                    message: .deleteMessage,
                    confirm: .deleteConfirm
                ) {
                    book.delete(cheese)
                }
            } label: {
                Text(.pageDelete).touchTarget()
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.colors.accent)
            .accessibilityIdentifier("delete-cheese")
        }
    }
}

enum CheesePageField: TypedField {
    case name
    case description
    case tags

    var label: LocalizedStringResource {
        switch self {
        case .name: .pageNameLabel
        case .description: .pageDescriptionLabel
        case .tags: .tagsLabel
        }
    }
}
