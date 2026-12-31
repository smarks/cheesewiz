import CheeseWizCore
import SwiftUI

/// The fields of the logs that take typing. An entry's is told from the others' by the
/// identifier of its record.
enum LogField: TypedField {
    case whereBought(UUID)
    case tastingNotes(UUID)
    case milkSource
    case journalText(UUID)
    case verdict

    var label: LocalizedStringResource {
        switch self {
        case .whereBought: .tastingBoughtLabel
        case .tastingNotes: .tastingNotesLabel
        case .milkSource: .batchMilk
        case .journalText: .batchJournalNote
        case .verdict: .batchVerdict
        }
    }
}

/// A screen of the logs: one column that scrolls, headed by its title.
struct LogPage<Content: View>: View {
    let title: LocalizedStringResource
    @Binding var editing: LogEditing
    @ViewBuilder let content: Content

    @State private var position = ScrollPosition(idType: UUID.self)
    /// Whether there is more of the page than the window shows. One that is all in view
    /// would be pushed up under the bar.
    @State private var hasMoreToShow = false
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                Text(title)
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page-title")
                content
            }
            .pageColumn()
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { page in
            let insets = page.contentInsets.top + page.contentInsets.bottom
            return page.contentSize.height > page.containerSize.height - insets
        } action: {
            hasMoreToShow = $1
        }
        .onChange(of: editing.entryToShow) {
            // With no anchor the page moves sideways too, by the width of its margin.
            if let entry = editing.entryToShow, hasMoreToShow {
                position.scrollTo(id: entry, anchor: .top)
            }
            editing.entryToShow = nil
        }
        .asks($editing.question)
        .navigationTitle(Text(title))
        // The page has it, in type that grows and with room to wrap.
        .toolbar(removing: .title)
    }
}

/// A label, and what it names beside it, at the other edge of the page.
struct LogLine<Content: View>: View {
    let label: LocalizedStringResource
    /// VoiceOver passes the label over where the control beside it says the same.
    var readsLabel = false
    /// The text size from which the content stands under the label. A text with its buttons
    /// has no room beside it much sooner than a date.
    var stacksFrom = DynamicTypeSize.accessibility1
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        RowOrStack(spacing: 8, stacksFrom: stacksFrom) {
            Text(label).quietText().accessibilityHidden(!readsLabel)
            content.frame(
                maxWidth: .infinity,
                alignment: typeSize >= stacksFrom ? .leading : .trailing
            )
        }
    }
}

extension OpenBook {
    /// What a control such as a date picker is bound to: a part of a record that is
    /// changed whole, and saved at once.
    func binding<Record: AnyObject, Value>(
        to part: ReferenceWritableKeyPath<Record, Value>,
        of record: Record
    ) -> Binding<Value> {
        Binding { record[keyPath: part] } set: { value in
            self.change { _ in record[keyPath: part] = value }
        }
    }
}
