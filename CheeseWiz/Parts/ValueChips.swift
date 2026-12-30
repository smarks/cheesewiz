import CheeseWizCore
import SwiftUI

/// The names of values, as chips on as many lines as they need.
struct ValueChips: View {
    let names: [String]
    let alignment: HorizontalAlignment

    var body: some View {
        ChipLines(alignment: alignment) {
            if names.isEmpty {
                Text(.pageValuesNone).quietText().padding(.vertical, chipPadding)
            }
            ForEach(names, id: \.self) { name in
                Text(name).padding(.vertical, chipPadding).padding(.horizontal, 10).chip()
            }
        }
    }

    private let chipPadding: CGFloat = 3
}

/// Chips across the whole width, on as many lines as they need, kept to one edge.
struct ChipLines<Chips: View>: View {
    let alignment: HorizontalAlignment
    @ViewBuilder let chips: Chips

    var body: some View {
        FlowLayout(alignment: alignment) { chips }
            .frame(
                maxWidth: .infinity,
                alignment: Alignment(horizontal: alignment, vertical: .center)
            )
    }
}

extension View {
    /// The look of a chosen value.
    func chip() -> some View { modifier(ChipLook()) }
}

private struct ChipLook: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .font(theme.fonts.caption)
            .foregroundStyle(theme.colors.chipInk)
            .background(
                theme.colors.chipFill,
                in: .rect(cornerRadius: theme.shapes.chipCornerRadius)
            )
    }
}
