import CheeseWizCore
import SwiftUI

/// The description, edited in place. It grows with its text and scrolls when long.
struct DescriptionField: View {
    let book: OpenBook
    let cheese: Cheese
    let focus: FocusState<CheesePageField?>.Binding

    var body: some View {
        EditedInPlace(text: cheese.about, prompt: .pageDescriptionPrompt, lines: 2...10) {
            TextEditor(text: Binding { cheese.about } set: { book.changeAbout(cheese, to: $0) })
                .scrollContentBackground(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .padding(.horizontal, -Self.editorInset.width)
                .padding(.top, -Self.editorInset.height)
                // A little more room than the text needs. An editor whose text just fits
                // can still scroll, and takes a swipe meant for the page.
                .padding(.bottom, -Self.editorInset.height - 4)
                .focused(focus, equals: .description)
                .accessibilityLabel(Text(.pageDescriptionLabel))
                .accessibilityIdentifier("cheese-description")
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(10)
        .fieldOutline()
    }

    /// The space the system's editor leaves inside its own edges.
    #if os(macOS)
        private static let editorInset = CGSize(width: 5, height: 0)
    #else
        private static let editorInset = CGSize(width: 5, height: 8)
    #endif
}
