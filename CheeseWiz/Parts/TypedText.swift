import SwiftUI

/// Text of any length, typed where it stands. It grows with its text up to the most lines
/// it is given, then scrolls, and is saved whenever the typing pauses.
struct TypedText<Field: TypedField>: View {
    let book: OpenBook
    @Binding var text: String
    let label: LocalizedStringResource
    let prompt: LocalizedStringResource
    var title = FieldTitle.none
    var lines = 1...10
    let identifier: String
    /// The identifier of the record the text is in.
    let record: UUID
    let field: Field
    let focus: FocusState<Field?>.Binding

    var body: some View {
        EditedInPlace(
            book: book, text: $text, label: label, prompt: prompt, title: title, lines: lines,
            identifier: identifier, record: record, field: field, focus: focus
        ) {
            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .padding(.horizontal, -editorInset.width)
                .padding(.top, -editorInset.height)
                // A little more room than the text needs. An editor whose text just fits
                // can still scroll, and takes a swipe meant for the page.
                .padding(.bottom, -editorInset.height - 4)
                .focused(focus, equals: field)
                .accessibilityLabel(Text(label))
                // On the editor itself. Around it, iOS 26 also gives it to the unseen words
                // that measure the text, and those can then be found in its place.
                .accessibilityIdentifier(identifier)
        }
    }

    /// The space the system's editor leaves inside its own edges.
    private var editorInset: CGSize {
        #if os(macOS)
            CGSize(width: 5, height: 0)
        #else
            CGSize(width: 5, height: 8)
        #endif
    }
}
