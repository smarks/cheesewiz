import CheeseWizCore
import SwiftUI

/// One list of the book, the milks or the tags: each value with how many cheeses use it,
/// and a field to add another.
struct ValueListScreen: View {
    let book: OpenBook
    let kind: AttributeKind
    @State private var opened: AttributeValue?
    @State private var question: Question?

    var body: some View {
        SettingsPage(title: Text(kind.label)) {
            NewValue(book: book, kind: kind, isCovered: opened != nil)
            ValueRows(book: book, kind: kind, opened: $opened)
        }
        .onSettingsPaper(of: book)
        .navigationDestination(item: $opened) { value in
            ValueScreen(editor: ValueEditor(book: book, kind: kind, value: value)) {
                question = $0
            }
        }
        .asks($question)
    }
}

/// The field that adds a value. A view of its own, so that the list is not counted again for
/// every letter.
private struct NewValue: View {
    let book: OpenBook
    let kind: AttributeKind
    /// Whether the page of a value is open over the list. The cursor would come back from
    /// there, and the keyboard with it.
    let isCovered: Bool
    @State private var typed = ""
    @FocusState private var isTyping: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            RowOrStack(spacing: theme.spacing.gap) {
                SettingsField(text: $typed, prompt: .settingsListAddPrompt, onReturn: addByReturn)
                    .focused($isTyping)
                    .accessibilityIdentifier("new-value")
                Button(.settingsListAdd, action: add)
                    .buttonStyle(PillButtonStyle())
                    .disabled(problem != nil)
                    .accessibilityIdentifier("add-value")
            }
            if let problem {
                Text(problem).quietText().accessibilityIdentifier("new-value-problem")
            } else if kind.geocodes {
                Text(.settingsListAddRegion).quietText()
            }
        }
        .onChange(of: isCovered) { if isCovered { isTyping = false } }
    }

    /// Why Add is disabled.
    private var problem: LocalizedStringResource? {
        if book.snapshot.problem(withName: typed) != nil { return .settingsListAddEmpty }
        return book.snapshot.value(ofKind: kind, named: typed)
            .map { .settingsListAddPresent($0.name) }
    }

    private func add() {
        guard book.change({ try $0.value(ofKind: kind, named: typed) }) != nil else { return }
        typed = ""
    }

    /// Return comes whatever is in the field, and takes the cursor out of it. After a value
    /// that is added it stays, for the next one.
    private func addByReturn() {
        guard problem == nil else { return }
        add()
        isTyping = true
    }
}

private struct ValueRows: View {
    let book: OpenBook
    let kind: AttributeKind
    @Binding var opened: AttributeValue?

    var body: some View {
        let values = book.snapshot.values(ofKind: kind)
        let counts = book.snapshot.pageCounts(ofKind: kind)
        LazyVStack(alignment: .leading, spacing: 0) {
            if values.isEmpty { Text(.settingsListEmpty).quietInk() }
            ForEach(values) { value in
                PageRule()
                SettingsRow(
                    title: Text(value.name),
                    detail: .contentsCount(counts[value, default: 0])
                ) {
                    opened = value
                }
                .accessibilityIdentifier("value")
            }
        }
    }
}
