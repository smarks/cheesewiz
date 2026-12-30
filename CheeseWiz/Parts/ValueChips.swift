import CheeseWizCore
import SwiftUI

/// The values of one kind that a cheese has, as chips. VoiceOver reads the kind and its
/// values as one element.
struct ValueChips: View {
    let kind: AttributeKind
    let names: [String]
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        FlowLayout(alignment: alignment) {
            if names.isEmpty {
                Text(.pageValuesNone).quietText().padding(.vertical, Chip.verticalPadding)
            }
            ForEach(names, id: \.self) { Chip(name: $0) }
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        .accessibilityElement(children: .ignore)
        // On the Mac an element with no role has no value.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(kind.label))
        .accessibilityValue(
            names.isEmpty ? Text(.pageValuesNone) : Text(names.formatted(.list(type: .and)))
        )
        .accessibilityIdentifier("values-\(kind.key)")
    }
}

private struct Chip: View {
    let name: String
    @Environment(\.theme) private var theme

    static let verticalPadding: CGFloat = 3

    var body: some View {
        Text(name)
            .font(theme.fonts.caption)
            .foregroundStyle(theme.colors.chipInk)
            .padding(.horizontal, 10)
            .padding(.vertical, Self.verticalPadding)
            .background(theme.colors.chipFill, in: .rect(cornerRadius: theme.shapes.chipCornerRadius))
    }
}
