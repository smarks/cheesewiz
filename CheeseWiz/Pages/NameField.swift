import CheeseWizCore
import SwiftUI

/// The name of a cheese or a recipe, edited in place on as many lines as it needs.
/// `NameEdit` deals with the line breaks that such a field takes.
struct NameField<Field: TypedField>: View {
    let book: OpenBook
    @Binding var name: String
    let prompt: LocalizedStringResource
    /// The identifier of the record that has the name.
    let record: UUID
    let field: Field
    let focus: FocusState<Field?>.Binding
    let identifier: String
    let whenClosed: (() -> Void)?
    /// What the field shows: the name, except just after a line break went in. A field goes
    /// on showing what was typed, whatever its binding made of it, until it is given
    /// another text.
    @State private var shown: String
    /// A text that was in the field as it closed and that the name was not given. The Mac's
    /// field writes its text once more as it goes, which would bring this one back.
    @State private var refused: String?
    @Environment(\.theme) private var theme

    init(
        book: OpenBook,
        name: Binding<String>,
        prompt: LocalizedStringResource,
        record: UUID,
        field: Field,
        focus: FocusState<Field?>.Binding,
        identifier: String,
        whenClosed: (() -> Void)? = nil
    ) {
        self.book = book
        _name = name
        self.prompt = prompt
        self.record = record
        self.field = field
        self.focus = focus
        self.identifier = identifier
        self.whenClosed = whenClosed
        _shown = State(initialValue: name.wrappedValue)
    }

    var body: some View {
        EditedInPlace(
            book: book, text: $name, label: .pageNameLabel, prompt: prompt, lines: 1...20,
            isWide: false, identifier: identifier, record: record, field: field, focus: focus,
            whenClosed: close
        ) {
            // Vertical, so that a long name wraps.
            TextField(text: text, prompt: Text(verbatim: ""), axis: .vertical) {}
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .focused(focus, equals: field)
                .onSubmit { focus.wrappedValue = nil }
                .onAppear { refused = nil }
                .accessibilityLabel(Text(.pageNameLabel))
                // On the field itself. Around more than the field, it names an element that
                // is not quite where the field is.
                .accessibilityIdentifier(identifier)
        }
        .font(theme.fonts.title)
        .onChange(of: shown == name) { shown = name }
    }

    private func close() {
        let left = name
        if let whenClosed { whenClosed() } else { book.saveRecords() }
        if name != left { refused = left }
    }

    private var text: Binding<String> {
        Binding {
            shown
        } set: { typed in
            guard typed != refused else { return }
            let edit = NameEdit(from: name, to: typed)
            // At once, so that a save made just after has it.
            name = edit.name
            shown = typed
            if edit.endsTyping { focus.wrappedValue = nil }
        }
    }
}
