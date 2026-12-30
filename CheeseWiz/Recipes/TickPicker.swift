import CheeseWizCore
import SwiftUI

/// The records a picker was opened with. It keeps offering them all while it is open, so
/// that a slip can be unticked where it was ticked.
struct Offer<Record>: Identifiable {
    let id = UUID()
    let records: NameList<Record>
}

/// Records to tick, in a list that a search field narrows. Every tick is in the book at once.
struct TickPicker<Record: Identifiable>: View {
    let book: OpenBook
    let title: LocalizedStringResource
    let offered: NameList<Record>
    let name: (Record) -> String
    var detail: (Record) -> LocalizedStringResource? = { _ in nil }
    /// Asked each time the list is drawn.
    let ticked: () -> [Record]
    let toggle: (Record) -> Void

    @State private var typed = ""
    @Environment(\.theme) private var theme

    var body: some View {
        PickerFrame(
            book: book, title: title, prompt: .recipesPickerSearch, typed: $typed,
            keys: PickerKeys<Record.ID>()
        ) { _ in rows }
    }

    private var rows: some View {
        let shown = offered.holding(typed)
        let ticked = Set(ticked().map(\.id))
        return LazyVStack(alignment: .leading, spacing: 0) {
            if shown.isEmpty { Text(.recipesPickerNothing).quietInk().padding(.vertical, 6) }
            ForEach(shown) { record in
                let isTicked = ticked.contains(record.id)
                Button {
                    toggle(record)
                } label: {
                    row(record, isTicked: isTicked)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isTicked ? .isSelected : [])
                .accessibilityIdentifier("picker-row")
                PageRule()
            }
        }
    }

    private func row(_ record: Record, isTicked: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.gap) {
            FlowLayout {
                Text(name(record))
                if let detail = detail(record) { Text(detail).quietText() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isTicked {
                Image(systemName: "checkmark")
                    .foregroundStyle(theme.colors.accent)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(6)
        .touchTarget()
    }
}
