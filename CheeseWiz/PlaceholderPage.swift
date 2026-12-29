import CheeseWizCore
import SwiftUI

/// The one page the app has until phase 2 of docs/plan.md brings the cheese page.
struct PlaceholderPage: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(.placeholderTitle)
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("placeholder-title")
                Rectangle()
                    .fill(theme.colors.rule)
                    .frame(height: 1)
                Text(.placeholderBody)
                    .font(theme.fonts.body)
                Text(theme.name)
                    .font(theme.fonts.caption)
                    .foregroundStyle(theme.colors.chipInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        theme.colors.chipFill,
                        in: .rect(cornerRadius: theme.shapes.cornerRadius)
                    )
                    .accessibilityIdentifier("placeholder-theme")
            }
            .foregroundStyle(theme.colors.ink)
            .frame(maxWidth: 640, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(theme.colors.paper)
    }
}

#Preview("Notebook") {
    PlaceholderPage()
}

#Preview("Plain") {
    PlaceholderPage()
        .environment(\.theme, .plain)
}
