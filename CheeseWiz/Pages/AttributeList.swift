import CheeseWizCore
import SwiftUI

/// The attributes, each a field that opens the picker, and the tags, which are typed.
struct AttributeList: View {
    let book: OpenBook
    let cheese: Cheese
    let rows: [CheeseValues.OfKind]
    let focus: FocusState<CheesePageField?>.Binding
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(rows) { row in
                switch row.kind.entry {
                case .picked: AttributeField(book: book, cheese: cheese, row: row, focus: focus)
                case .typed: TagsField(book: book, cheese: cheese, row: row, focus: focus)
                }
            }
        }
    }

    /// On iOS the rows are as tall as a finger needs, which is room enough.
    private var spacing: CGFloat {
        #if os(iOS)
            0
        #else
            theme.spacing.gap
        #endif
    }
}

/// The label of a kind and what the cheese has of it: in an outline beside the label, or
/// on a narrow page at its trailing edge.
struct ValueRow<Content: View>: View {
    let kind: AttributeKind
    /// Given the edge its chips keep to.
    @ViewBuilder let content: (HorizontalAlignment) -> Content

    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 60
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        RowOrStack(spacing: 8) {
            Text(kind.label).quietText()
                .frame(minWidth: labelWidth, alignment: .leading)
                .accessibilityHidden(true)
            if width == .compact {
                content(typeSize.isAccessibilitySize ? .leading : .trailing)
            } else {
                content(.leading).padding(6).fieldOutline()
            }
        }
        .touchTarget()
    }
}
