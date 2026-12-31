import CheeseWizCore
import SwiftUI

/// The dated notes of a batch, from its first day on.
struct BatchJournal: View {
    let book: OpenBook
    let batch: Batch
    @Binding var editing: LogEditing
    let focus: FocusState<LogField?>.Binding
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
            Text(.batchJournal)
                .font(theme.fonts.heading)
                .accessibilityAddTraits(.isHeader)
            LogEntries(
                book: book,
                entries: book.snapshot.journalEntries(of: batch),
                editing: $editing,
                focus: focus,
                beside: { _ in }
            ) { entry in
                NoteFields(book: book, entry: entry, focus: focus)
            }
            Button(.batchJournalAdd, action: add)
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("add-note")
        }
    }

    private func add() {
        if let entry = book.change({ try $0.addJournalEntry(to: batch) }) { editing.begin(entry) }
    }
}

extension JournalEntry: LogEntry {
    var firstField: LogField { .journalText(recordIdentifier) }
    var deleteLabel: LocalizedStringResource { .batchJournalDelete(day.formatted()) }
    var deleteTitle: LocalizedStringResource { .batchJournalDeleteTitle(day.formatted()) }
    var deleteMessage: LocalizedStringResource { .batchJournalDeleteMessage }
    func delete(from book: Book) throws { try book.delete(self) }
}

private struct NoteFields: View {
    let book: OpenBook
    @Bindable var entry: JournalEntry
    let focus: FocusState<LogField?>.Binding

    var body: some View {
        TypedText(
            book: book,
            text: $entry.text,
            label: .batchJournalNote,
            prompt: .batchJournalPrompt,
            lines: 2...10,
            identifier: "journal-text",  // not displayed
            record: entry.recordIdentifier,
            field: .journalText(entry.recordIdentifier),
            focus: focus
        )
        PhotoStrip(book: book, owner: .journalEntry(entry))
    }
}
