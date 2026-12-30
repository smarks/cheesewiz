import CheeseWizCore
import SwiftUI

/// The bar above a cheese page. The arrows are in the bar at its foot.
struct CheesePageToolbar: ToolbarContent {
    let book: OpenBook
    let focus: FocusState<CheesePageField?>.Binding

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            WordedBarButton(
                title: .contentsTitle,
                systemImage: "list.bullet",
                action: book.openContents
            )
            .accessibilityIdentifier("contents-button")
        }
        ToolbarItem(placement: .primaryAction) { NewCheeseButton(book: book) }
        #if os(iOS)
            // The description takes Return as a new line, so typing needs another way to
            // end. It is up here because with a keyboard of its own attached, an iPad puts
            // a button of the keyboard's over the arrows.
            if focus.wrappedValue != nil {
                if #available(iOS 26, *) {
                    // Or the two share one capsule and look like one button.
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(.editingDone) { focus.wrappedValue = nil }
                        .accessibilityIdentifier("editing-done")
                }
            }
        #endif
    }
}

/// A button in the bar that shows its words beside its symbol. iOS would leave the words of
/// a `Label` out, whatever its style.
struct WordedBarButton: View {
    let title: LocalizedStringResource
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).accessibilityHidden(true)
                Text(title)
            }
        }
    }
}

struct NewCheeseButton: View {
    let book: OpenBook
    @Environment(\.theme) private var theme

    var body: some View {
        Button(.cheeseNew, systemImage: "plus", action: book.addCheese)
            .tint(theme.colors.ink)
            .accessibilityIdentifier("new-cheese-button")
    }
}
