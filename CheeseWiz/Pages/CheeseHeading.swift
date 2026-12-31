import CheeseWizCore
import SwiftUI

/// The name, edited in place, with the summary of the logs beside it.
struct CheeseHeading: View {
    let book: OpenBook
    let cheese: Cheese
    let focus: FocusState<CheesePageField?>.Binding

    var body: some View {
        FlowLayout(spacing: 10) {
            NameField(
                name: Binding { cheese.name } set: { book.rename(cheese, to: $0) },
                prompt: .pageNamePrompt,
                field: .name,
                focus: focus,
                identifier: "cheese-name"  // not displayed
            )
            .outlinedWhileEdited(focus.wrappedValue == .name)
            .savesAtPauses(in: cheese.name, of: book)
            SummaryLine(summary: LogSummary(of: cheese, in: book.snapshot))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
