import CheeseWizCore
import SwiftUI

/// One batch: how it was made, its journal, and how it turned out.
struct BatchScreen: View {
    let book: OpenBook
    let batch: Batch

    @FocusState private var focus: LogField?
    @State private var editing = LogEditing()
    /// Set in the step that deletes the batch. The screen is then still sliding away, and
    /// a record that is gone cannot be read.
    @State private var isDeleted = false
    @Environment(\.theme) private var theme

    var body: some View {
        if !isDeleted {
            LogPage(title: .batchTitle(batch.dayMade.formatted()), editing: $editing) {
                if let page = batch.cheese.flatMap(book.snapshot.page(showing:)) {
                    Text(page.displayName).quietText()
                }
                BatchFacts(book: book, batch: batch, focus: $focus)
                BatchJournal(book: book, batch: batch, editing: $editing, focus: $focus)
                BatchVerdict(book: book, batch: batch, focus: $focus)
                PageRule()
                Button(role: .destructive, action: askToDelete) {
                    Text(.batchDelete).touchTarget()
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.colors.accent)
                .accessibilityIdentifier("delete-batch")
            }
            .typing(in: $focus, of: book)
        }
    }

    private func askToDelete() {
        editing.question = Question(
            title: .batchDeleteTitle(batch.dayMade.formatted()),
            message: .batchDeleteMessage,
            confirm: .logDeleteConfirm
        ) {
            isDeleted = true
            book.delete(batch)
        }
    }
}

/// How the batch was made, and how long it has aged.
private struct BatchFacts: View {
    let book: OpenBook
    @Bindable var batch: Batch
    let focus: FocusState<LogField?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LogLine(label: .batchMadeOn) {
                LogDate(label: .batchMadeOn, day: book.binding(to: \.dayMade, of: batch))
            }
            LogLine(label: .batchRecipe) { RecipeFollowedField(book: book, batch: batch) }
            LogLine(label: .batchMilk, stacksFrom: .xxLarge) {
                TypedText(
                    book: book,
                    text: $batch.milkSource,
                    label: .batchMilk,
                    prompt: .batchMilkPrompt,
                    identifier: "milk-source",  // not displayed
                    record: batch.recordIdentifier,
                    field: .milkSource,
                    focus: focus
                )
            }
            LogLine(label: .batchAging, readsLabel: true) { AgingText(batch: batch) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("aging")
        }
    }
}

/// How the batch turned out, and when it was opened.
private struct BatchVerdict: View {
    let book: OpenBook
    @Bindable var batch: Batch
    let focus: FocusState<LogField?>.Binding
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            Text(.batchVerdict)
                .font(theme.fonts.heading)
                .accessibilityAddTraits(.isHeader)
            RatingControl(rating: book.binding(to: \.verdictRating, of: batch))
            LogLine(label: .batchOpened) { opened }
            TypedText(
                book: book,
                text: $batch.verdictNotes,
                label: .batchVerdict,
                prompt: .batchVerdictPrompt,
                lines: 2...10,
                identifier: "verdict-notes",  // not displayed
                record: batch.recordIdentifier,
                field: .verdict,
                focus: focus
            )
        }
    }

    @ViewBuilder private var opened: some View {
        let dayOpened = book.binding(to: \.dayOpened, of: batch)
        FlowLayout(spacing: theme.spacing.gap) {
            if let day = batch.dayOpened {
                LogDate(
                    label: .batchOpened,
                    day: Binding { batch.dayOpened ?? day } set: { dayOpened.wrappedValue = $0 }
                )
                Button(.batchOpenedClear) { dayOpened.wrappedValue = nil }
                    .accessibilityIdentifier("clear-opened")
            } else {
                Button(.batchOpenedToday) { dayOpened.wrappedValue = .today }
                    .accessibilityIdentifier("opened-today")
            }
        }
        .buttonStyle(PillButtonStyle())
    }
}
