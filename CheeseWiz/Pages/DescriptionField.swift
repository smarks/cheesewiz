import CheeseWizCore
import SwiftUI

/// The description, edited in place. The editor grows with its text and scrolls when long.
struct DescriptionField: View {
    let book: OpenBook
    let cheese: Cheese
    let focus: FocusState<CheesePageField?>.Binding

    var body: some View {
        TypedText(
            book: book,
            text: Binding { cheese.about } set: { book.changeAbout(cheese, to: $0) },
            label: .pageDescriptionLabel,
            prompt: .pageDescriptionPrompt,
            title: .small,
            lines: 2...10,
            identifier: "cheese-description",  // not displayed
            record: cheese.recordIdentifier,
            field: .description,
            focus: focus
        )
    }
}
