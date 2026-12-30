import CheeseWizCore
import SwiftUI

/// The name, edited in place, with the summary of the logs beside it.
struct CheeseHeading: View {
    let book: OpenBook
    let cheese: Cheese
    let focus: FocusState<CheesePageField?>.Binding

    var body: some View {
        FlowLayout(spacing: 10) {
            NameField(book: book, cheese: cheese, focus: focus)
            SummaryLine(summary: LogSummary(of: cheese, in: book.snapshot))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
