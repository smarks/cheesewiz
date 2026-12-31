import CheeseWizCore
import SwiftUI

extension View {
    /// Small text that stands back from the page: labels, counts, what is missing.
    func quietText() -> some View { modifier(QuietText()) }

    /// The ink of quiet text, at whatever size the text has.
    func quietInk() -> some View { modifier(QuietInk()) }

    /// The one column of a page: its margins, its greatest width, and its place in a wider
    /// window.
    func pageColumn(upTo width: KeyPath<Theme.Spacing, CGFloat> = \.pageWidth) -> some View {
        modifier(PageColumn(width: width))
    }

    /// The thin outline of a field.
    func fieldOutline() -> some View { modifier(FieldOutline()) }

    /// Room around a small control for a finger. A pointer needs none.
    func touchTarget() -> some View {
        #if os(iOS)
            frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        #else
            contentShape(.rect)
        #endif
    }
}

private struct QuietText: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.font(theme.fonts.caption).quietInk()
    }
}

private struct QuietInk: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.foregroundStyle(theme.colors.ink.opacity(contrast == .increased ? 1 : 0.72))
    }
}

private struct PageColumn: ViewModifier {
    let width: KeyPath<Theme.Spacing, CGFloat>
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, theme.spacing.pageMargin.width)
            .padding(.vertical, theme.spacing.pageMargin.height)
            .frame(maxWidth: theme.spacing[keyPath: width], alignment: .leading)
            .frame(maxWidth: .infinity)
            .modifier(CursorInSight())
    }
}

private struct FieldOutline: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                .strokeBorder(theme.colors.outline)
        }
    }
}

/// The wireframe's button: an outline with round ends, dashed while it is disabled, and
/// filled while it is pressed or stands for what is chosen.
struct PillButtonStyle: ButtonStyle {
    /// Of a row of choices, the one that holds.
    var isChosen = false
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let isFilled = isChosen || configuration.isPressed
        let ink = isFilled ? theme.colors.chipInk : theme.colors.ink
        configuration.label
            .foregroundStyle(ink.opacity(isEnabled ? 1 : 0.6))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(isFilled ? theme.colors.chipFill : theme.colors.paper, in: Pill())
            .overlay {
                Pill().strokeBorder(
                    isChosen ? theme.colors.accent : theme.colors.outline,
                    style: StrokeStyle(lineWidth: 1, dash: isEnabled ? [] : theme.shapes.dash)
                )
            }
            .touchTarget()
    }
}

/// A capsule, but one whose ends stop growing with its height: around two lines of the
/// largest text they would cut through the words.
private struct Pill: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let inner = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let radius = min(inner.height / 2, 22 - insetAmount)
        // Continuous corners take more of the side than this leaves them, and its outline would
        // stick out at the ends.
        return Path(roundedRect: inner, cornerRadius: radius, style: .circular)
    }

    func inset(by amount: CGFloat) -> Pill { Pill(insetAmount: insetAmount + amount) }
}

/// A line across the page.
struct PageRule: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle().fill(theme.colors.rule).frame(height: 1).accessibilityHidden(true)
    }
}
