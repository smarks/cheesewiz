import CheeseWizCore
import SwiftUI

/// A record that a log lists by its day and that is edited where it stands.
protocol LogEntry: AnyObject {
    var recordIdentifier: UUID { get }
    var day: Day { get set }
    /// Takes the cursor when the entry has just been added.
    var firstField: LogField { get }
    var deleteLabel: LocalizedStringResource { get }
    var deleteTitle: LocalizedStringResource { get }
    var deleteMessage: LocalizedStringResource { get }
    func delete(from book: Book) throws
}

/// What a page of the logs is in the middle of. Entries go by the identifiers of their
/// records.
struct LogEditing {
    /// An entry for the page to scroll to.
    var entryToShow: UUID?
    /// An entry that is to have the cursor and which of its fields, until one has taken it.
    fileprivate var awaitingCursor: (entry: UUID, field: LogField)?
    var question: Question?

    mutating func begin(_ entry: some LogEntry) {
        begin(entry.recordIdentifier, in: entry.firstField)
    }

    mutating func begin(_ entry: UUID, in field: LogField) {
        awaitingCursor = (entry, field)
        entryToShow = entry
    }
}

/// The entries of a log that are edited in place: each has its date, what stands beside
/// that, a button that deletes it, and its fields.
struct LogEntries<Entry: LogEntry, Beside: View, Fields: View>: View {
    let book: OpenBook
    let entries: [Entry]
    @Binding var editing: LogEditing
    let focus: FocusState<LogField?>.Binding
    @ViewBuilder let beside: (Entry) -> Beside
    @ViewBuilder let fields: (Entry) -> Fields
    @Environment(\.theme) private var theme

    var body: some View {
        LogList(entries: entries, identifier: \.recordIdentifier) { entry in
            VStack(alignment: .leading, spacing: theme.spacing.gap) {
                RowOrStack(spacing: theme.spacing.gap) {
                    FlowLayout(spacing: theme.spacing.gap) {
                        LogDate(label: .logDate, day: day(of: entry))
                        beside(entry)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    deleteButton(for: entry)
                }
                fields(entry)
            }
            .putCursor(
                in: editing.awaitingCursor?.field ?? entry.firstField,
                of: focus,
                when: editing.awaitingCursor?.entry == entry.recordIdentifier
            )
        }
        .onChange(of: focus.wrappedValue) { _, field in
            if field != nil { editing.awaitingCursor = nil }
        }
    }

    /// Another day can take the entry to another place in the log, and the page follows.
    private func day(of entry: Entry) -> Binding<Day> {
        Binding { entry.day } set: { day in
            book.change { _ in entry.day = day }
            editing.entryToShow = entry.recordIdentifier
        }
    }

    private func deleteButton(for entry: Entry) -> some View {
        Button(role: .destructive) {
            editing.question = Question(
                title: entry.deleteTitle,
                message: entry.deleteMessage,
                confirm: .logDeleteConfirm
            ) {
                // The cursor may be in the entry.
                focus.wrappedValue = nil
                book.change { try entry.delete(from: $0) }
            }
        } label: {
            Image(systemName: "trash").touchTarget()
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.colors.accent)
        .accessibilityLabel(Text(entry.deleteLabel))
        .accessibilityIdentifier("delete-entry")
    }
}

/// The items of a log, one under the other, each made when it is scrolled to.
struct LogList<Item, Row: View>: View {
    let entries: [Item]
    let identifier: KeyPath<Item, UUID>
    @ViewBuilder let row: (Item) -> Row
    @Environment(\.theme) private var theme

    var body: some View {
        LazyVStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
            ForEach(entries, id: identifier) { entry in
                VStack(alignment: .leading, spacing: theme.spacing.gap) {
                    PageRule()
                    row(entry)
                }
            }
        }
        .scrollTargetLayout()
    }
}
