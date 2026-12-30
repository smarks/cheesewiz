import CheeseWizCore
import SwiftUI

/// The batches made of a cheese, the latest first. Each opens a screen of its own.
struct MakesScreen: View {
    let book: OpenBook
    let cheese: Cheese

    var body: some View {
        let batches = book.snapshot.batches(of: cheese)
        LogPage(title: .batchListTitle(cheese.displayName), editing: .constant(LogEditing())) {
            if batches.isEmpty {
                Text(.batchListNone).quietText().accessibilityIdentifier("no-batches")
            }
            LogList(entries: batches, identifier: \.recordIdentifier) { batch in
                BatchRow(book: book, batch: batch)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(.batchAdd, systemImage: "plus", action: add)
                    .accessibilityIdentifier("add-batch")
            }
        }
    }

    private func add() {
        if let batch = book.change({ try $0.addBatch(to: cheese) }) { book.open(.batch(batch)) }
    }
}

private struct BatchRow: View {
    let book: OpenBook
    let batch: Batch
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            book.open(.batch(batch))
        } label: {
            HStack(spacing: theme.spacing.gap) {
                VStack(alignment: .leading, spacing: 4) {
                    FlowLayout(spacing: theme.spacing.gap) {
                        Text(batch.dayMade.formatted()).font(theme.fonts.bodyStrong)
                        if let rating = batch.verdictRating {
                            StarRow(rating: rating)
                                .foregroundStyle(theme.colors.accent)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(
                                    Text(.summaryRating(rating.rawValue.formatted()))
                                )
                        }
                    }
                    if let recipe = RecipeFollowed(by: batch, in: book.snapshot).name {
                        Text(recipe)
                    }
                    AgingText(batch: batch).quietText()
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").quietText().accessibilityHidden(true)
            }
            .touchTarget()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("batch-row")
    }
}

/// How long a batch has aged, in words, or why there is no saying.
struct AgingText: View {
    let batch: Batch

    var body: some View {
        EachDay { today in Text(Self.words(for: batch, today: today)) }
    }

    static func words(for batch: Batch, today: Day) -> LocalizedStringResource {
        let time: LocalizedStringResource
        switch Aging(madeOn: batch.dayMade, openedOn: batch.dayOpened, today: today) {
        case .notMadeYet: return .batchAgingNotMade
        case .openedBeforeMade: return .batchAgingOpenedBefore
        case .lessThanADay: time = .batchAgingToday
        case .days(let count): time = .batchAgingDays(count)
        case .months(let count): time = .batchAgingMonths(count)
        }
        guard let opened = batch.dayOpened, opened <= today else { return time }
        return .batchAgingOpened(String(localized: time), opened.formatted())
    }
}
