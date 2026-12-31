import CheeseWizCore
import SwiftUI

/// The tastings of a cheese, newest first.
struct TastingsScreen: View {
    let book: OpenBook
    let cheese: Cheese

    @FocusState private var focus: LogField?
    @State private var editing = LogEditing()

    var body: some View {
        let tastings = book.snapshot.tastings(of: cheese)
        LogPage(title: .tastingTitle(cheese.displayName), editing: $editing) {
            if tastings.isEmpty {
                Text(.tastingNone).quietText().accessibilityIdentifier("no-tastings")
            }
            LogEntries(book: book, entries: tastings, editing: $editing, focus: $focus) { tasting in
                RatingControl(rating: book.binding(to: \.rating, of: tasting))
            } fields: { tasting in
                TastingFields(book: book, tasting: tasting, focus: $focus)
            }
        }
        .typing(in: $focus, of: book)
        .onChange(of: book.tastingAwaitingNotes, initial: true) {
            guard let tasting = book.tastingAwaitingNotes else { return }
            book.tastingAwaitingNotes = nil
            editing.begin(tasting, in: .tastingNotes(tasting))
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(.tastingAdd, systemImage: "plus", action: add)
                    .accessibilityIdentifier("add-tasting")
            }
        }
    }

    private func add() {
        if let tasting = book.change({ try $0.addTasting(to: cheese) }) { editing.begin(tasting) }
    }
}

extension Tasting: LogEntry {
    var firstField: LogField { .whereBought(recordIdentifier) }
    var deleteLabel: LocalizedStringResource { .tastingDelete(day.formatted()) }
    var deleteTitle: LocalizedStringResource { .tastingDeleteTitle(day.formatted()) }
    var deleteMessage: LocalizedStringResource { .tastingDeleteMessage }
    func delete(from book: Book) throws { try book.delete(self) }
}

private struct TastingFields: View {
    let book: OpenBook
    @Bindable var tasting: Tasting
    let focus: FocusState<LogField?>.Binding

    var body: some View {
        LogLine(label: .tastingBought, stacksFrom: .xxLarge) {
            TypedText(
                book: book,
                text: $tasting.whereBought,
                label: .tastingBought,
                prompt: .tastingBoughtPrompt,
                identifier: "tasting-bought",  // not displayed
                record: tasting.recordIdentifier,
                field: .whereBought(tasting.recordIdentifier),
                focus: focus
            )
        }
        TypedText(
            book: book,
            text: $tasting.notes,
            label: .tastingNotesLabel,
            prompt: .tastingNotesPrompt,
            lines: 2...10,
            identifier: "tasting-notes",  // not displayed
            record: tasting.recordIdentifier,
            field: .tastingNotes(tasting.recordIdentifier),
            focus: focus
        )
        PhotoStrip(book: book, owner: .tasting(tasting))
    }
}
