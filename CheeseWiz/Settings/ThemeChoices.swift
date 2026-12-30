import CheeseWizCore
import SwiftUI

/// Every theme there is, each with a sample. The one in use is not a button to press.
struct ThemeChoices: View {
    @Environment(ThemeSetting.self) private var setting
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            ForEach(Theme.all) { choice in
                let isInUse = choice.id == setting.theme.id
                Button {
                    setting.choose(choice)
                } label: {
                    RowOrStack(spacing: theme.spacing.sectionGap) {
                        ThemeSample(theme: choice)
                        Text(choice.name)
                        if isInUse { Text(.settingsThemeInUse).quietText() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .touchTarget()
                }
                .buttonStyle(ThemeChoiceStyle())
                .disabled(isInUse)
                .accessibilityAddTraits(isInUse ? .isSelected : [])
                .accessibilityIdentifier("theme-\(choice.id)")
            }
        }
    }
}

/// The plain style would draw the theme in use pale, as a button that is disabled.
private struct ThemeChoiceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A corner of a page in the theme's own paper, ink and fonts.
private struct ThemeSample: View {
    let theme: Theme
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 92

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
        VStack(alignment: .leading, spacing: 5) {
            Text(.settingsThemeSample).font(theme.fonts.heading)
            Rectangle().fill(theme.colors.rule).frame(height: 1)
            Text(.settingsThemeSampleValue)
                .font(theme.fonts.caption)
                .foregroundStyle(theme.colors.chipInk)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(
                    theme.colors.chipFill,
                    in: .rect(cornerRadius: theme.shapes.chipCornerRadius)
                )
        }
        .lineLimit(1)
        .foregroundStyle(theme.colors.ink)
        .padding(theme.spacing.gap)
        .frame(width: width)
        .background(theme.colors.paper, in: shape)
        .overlay { shape.strokeBorder(theme.colors.outline) }
        .accessibilityHidden(true)
    }
}
