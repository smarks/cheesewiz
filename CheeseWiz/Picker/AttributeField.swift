import CheeseWizCore
import SwiftUI

/// The chosen values of one attribute. Pressing them opens the picker. VoiceOver reads the
/// attribute and its values as one button.
struct AttributeField: View {
    let book: OpenBook
    let cheese: Cheese
    let row: CheeseValues.OfKind
    let focus: FocusState<CheesePageField?>.Binding

    @State private var picker: ValuePicker?

    var body: some View {
        Button {
            focus.wrappedValue = nil
            // The picker has a field of its own, and a half typed tag is left for it.
            book.saveEdits()
            picker = ValuePicker(
                book: book,
                cheese: cheese,
                kind: row.kind,
                lookup: makePlaceLookup()
            )
        } label: {
            ValueRow(kind: row.kind) { alignment in
                HStack(spacing: 6) {
                    ValueChips(names: row.names, alignment: alignment)
                    Image(systemName: "chevron.down").quietText()
                }
            }
            .touchTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(row.kind.label))
        .accessibilityValue(
            row.names.isEmpty
                ? Text(.pageValuesNone) : Text(row.names.inOneLine)
        )
        .accessibilityIdentifier("values-\(row.kind.key)")
        .popover(item: $picker) { AttributePicker(picker: $0) }
    }

    /// A fixture book has a map service that asks nothing of Apple's servers.
    private func makePlaceLookup() -> any PlaceLookup {
        #if DEBUG
            if FixtureBook.isAskedFor { return FixturePlaceLookup() }
        #endif
        return MapKitPlaceLookup()
    }
}
