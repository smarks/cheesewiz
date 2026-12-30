import CheeseWizCore
import SwiftUI

/// The bar above a cheese page. The arrows are in the bar at its foot.
struct CheesePageToolbar: ToolbarContent {
    let book: OpenBook
    let search: Search
    let focus: FocusState<CheesePageField?>.Binding
    @Environment(\.hasRoomForSearchBox) private var hasRoomForWords
    @Environment(\.theme) private var theme

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            contentsButton.accessibilityIdentifier("contents-button")
        }
        #if os(macOS)
            // The bar has no title, which would hold the rest at its right end.
            if #available(macOS 26, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            } else {
                ToolbarItem(placement: .primaryAction) { Spacer() }
            }
        #endif
        SearchBarItem(book: book, search: search) { focus.wrappedValue = nil }
        ToolbarItem(placement: .primaryAction) { NewCheeseButton(book: book) }
        #if os(iOS)
            ToolbarItem(placement: .primaryAction) { SettingsButton(book: book) }
            EditingDone(focus: focus)
        #endif
    }

    /// On an iPhone its word makes room for Done while something is typed, or iOS would put
    /// Done in a menu.
    @ViewBuilder private var contentsButton: some View {
        if hasRoomForWords || focus.wrappedValue == nil {
            WordedBarButton(
                title: .contentsTitle,
                systemImage: "list.bullet",
                action: book.openContents
            )
        } else {
            Button(.contentsTitle, systemImage: "list.bullet", action: book.openContents)
                .tint(theme.colors.ink)
        }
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
