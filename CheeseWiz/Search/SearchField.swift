import CheeseWizCore
import SwiftUI

/// Where the reader types what to look for, with a button that empties it.
struct SearchField: View {
    @Binding var query: String
    let focus: FocusState<Bool>.Binding
    var prompt: LocalizedStringResource = .searchTitle
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").quietInk().accessibilityHidden(true)
            TextField(text: $query, prompt: Text(verbatim: "")) {}
                .textFieldStyle(.plain)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .focused(focus)
                .accessibilityLabel(Text(prompt))
                .accessibilityIdentifier("search-field")
                // The system's own prompt is fainter than the theme's quiet text.
                .background(alignment: .leading) {
                    if query.isEmpty {
                        // Smaller where it does not fit, as in the largest text on an iPhone.
                        Text(prompt).lineLimit(1).minimumScaleFactor(0.5)
                            .quietInk().accessibilityHidden(true)
                    }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    focus.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill").quietInk().contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(.searchClear))
                .accessibilityIdentifier("search-clear")
            }
        }
        .font(theme.fonts.body)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(theme.colors.paper, in: .rect(cornerRadius: theme.shapes.cornerRadius))
        .fieldOutline()
    }
}
