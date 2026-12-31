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

    /// The thin outline of a field. While the reader types in it, it is stronger and in the
    /// accent color, so that the end of the typing is seen even where no keyboard goes.
    func fieldOutline(isEdited: Bool = false) -> some View {
        modifier(FieldOutline(isEdited: isEdited))
    }

    /// The same for words that have no outline at rest. It takes no room, so nothing moves.
    func outlinedWhileEdited(_ isEdited: Bool) -> some View {
        overlay {
            if isEdited {
                Rectangle().hidden().fieldOutline(isEdited: true)
                    .padding(-6).allowsHitTesting(false)
            }
        }
    }

    /// The symbol of a small round button beside what it works on. Filled, it is the one that
    /// ends what is going on there.
    func smallSymbol(isFilled: Bool = false) -> some View {
        modifier(SmallSymbol(isFilled: isFilled))
            // Two of them stand side by side on the narrowest phone in the largest text.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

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

extension Theme.Spacing {
    /// What a column up to `widePageWidth` leaves between its margins in a window.
    func widePageRoom(in width: CGFloat) -> CGFloat {
        min(width, widePageWidth) - 2 * pageMargin.width
    }
}

private struct FieldOutline: ViewModifier {
    let isEdited: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                .strokeBorder(
                    isEdited ? theme.colors.accent : theme.colors.outline,
                    lineWidth: isEdited ? 2 : 1
                )
        }
    }
}

private struct SmallSymbol: ViewModifier {
    let isFilled: Bool
    @ScaledMetric private var size: CGFloat = {
        #if os(iOS)
            30
        #else
            22
        #endif
    }()
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .font(theme.fonts.caption)
            .imageScale(.large)
            .foregroundStyle(isFilled ? theme.colors.paper : theme.colors.ink)
            .frame(width: size, height: size)
            .background {
                if isFilled {
                    Circle().fill(theme.colors.accent)
                } else {
                    Circle().strokeBorder(theme.colors.outline)
                }
            }
            .touchTarget()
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
