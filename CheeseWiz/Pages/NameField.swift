import CheeseWizCore
import SwiftUI

/// The name, edited in place on as many lines as it needs. `NameEdit` deals with the line
/// breaks that such a field takes.
struct NameField: View {
    let book: OpenBook
    let cheese: Cheese
    let focus: FocusState<CheesePageField?>.Binding
    /// What the field shows: the name, except just after a line break went in. A field goes
    /// on showing what was typed, whatever its binding made of it, until it is given
    /// another text.
    @State private var shown: String
    @Environment(\.theme) private var theme

    init(book: OpenBook, cheese: Cheese, focus: FocusState<CheesePageField?>.Binding) {
        self.book = book
        self.cheese = cheese
        self.focus = focus
        _shown = State(initialValue: cheese.name)
    }

    var body: some View {
        EditedInPlace(text: cheese.name, prompt: .pageNamePrompt, lines: 1...20) {
            // Vertical, so that a long name wraps.
            TextField(text: text, prompt: Text(verbatim: ""), axis: .vertical) {}
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .focused(focus, equals: .name)
                .onSubmit { focus.wrappedValue = nil }
                .accessibilityLabel(Text(.pageNameLabel))
                .accessibilityIdentifier("cheese-name")
        }
        .font(theme.fonts.title)
        .onChange(of: shown == cheese.name) { shown = cheese.name }
    }

    private var text: Binding<String> {
        Binding {
            shown
        } set: { typed in
            let edit = NameEdit(from: cheese.name, to: typed)
            // At once, so that a save made just after has it.
            book.rename(cheese, to: edit.name)
            shown = typed
            if edit.endsTyping { focus.wrappedValue = nil }
        }
    }
}
