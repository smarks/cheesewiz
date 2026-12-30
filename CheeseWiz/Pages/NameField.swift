import CheeseWizCore
import SwiftUI

/// The name of a cheese or a recipe, edited in place on as many lines as it needs.
/// `NameEdit` deals with the line breaks that such a field takes.
struct NameField<Field: Hashable>: View {
    @Binding var name: String
    let prompt: LocalizedStringResource
    let field: Field
    let focus: FocusState<Field?>.Binding
    let identifier: String
    /// What the field shows: the name, except just after a line break went in. A field goes
    /// on showing what was typed, whatever its binding made of it, until it is given
    /// another text.
    @State private var shown: String
    @Environment(\.theme) private var theme

    init(
        name: Binding<String>,
        prompt: LocalizedStringResource,
        field: Field,
        focus: FocusState<Field?>.Binding,
        identifier: String
    ) {
        _name = name
        self.prompt = prompt
        self.field = field
        self.focus = focus
        self.identifier = identifier
        _shown = State(initialValue: name.wrappedValue)
    }

    var body: some View {
        EditedInPlace(text: name, prompt: prompt, lines: 1...20) {
            // Vertical, so that a long name wraps.
            TextField(text: text, prompt: Text(verbatim: ""), axis: .vertical) {}
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .focused(focus, equals: field)
                .onSubmit { focus.wrappedValue = nil }
                .accessibilityLabel(Text(.pageNameLabel))
                // On the field itself. Around more than the field, it names an element that
                // is not quite where the field is.
                .accessibilityIdentifier(identifier)
        }
        .font(theme.fonts.title)
        .onChange(of: shown == name) { shown = name }
    }

    private var text: Binding<String> {
        Binding {
            shown
        } set: { typed in
            let edit = NameEdit(from: name, to: typed)
            // At once, so that a save made just after has it.
            name = edit.name
            shown = typed
            if edit.endsTyping { focus.wrappedValue = nil }
        }
    }
}
