import CheeseWizCore
import SwiftUI

/// The bar above a cheese page. The arrows are in the bar at its foot.
struct CheesePageToolbar: ToolbarContent {
    let book: OpenBook
    let search: Search
    let focus: FocusState<CheesePageField?>.Binding
    /// Whether the bar has to have the check mark that ends the typing.
    let hasCheckMark: Bool
    @Environment(\.hasRoomForSearchBox) private var hasRoomForWords
    @Environment(\.barWidth) private var barWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some ToolbarContent {
        WaysOut(home: book.openHome, back: book.wayBack, isAmongMany: true)
        // What an iPhone's bar has no room for, iOS puts in a menu. So Contents has no word
        // there, and Settings is on Home.
        BookBarItems(
            book: book, search: search, namesContents: hasRoomForWords,
            hasSettings: hasRoomForWords && !hasCheckMark, hasSearchAndNew: !isCrowded
        ) {
            focus.wrappedValue = nil
        }
        #if os(iOS)
            if hasCheckMark { EditingDone(focus: focus) }
        #endif
    }

    /// Whether the check mark, which must not go into that menu, needs the place of search and
    /// New cheese on a narrow iPhone. On an iPad it takes only that of Settings.
    private var isCrowded: Bool {
        hasCheckMark && barWidth < (typeSize.isAccessibilitySize ? 400 : 370)
    }
}

/// What the bar of a cheese page and that of Home both have.
struct BookBarItems: ToolbarContent {
    let book: OpenBook
    let search: Search
    /// Whether the button for Contents shows its word beside its symbol.
    var namesContents = true
    var hasSettings = true
    var hasSearchAndNew = true
    /// Saves what is being typed on the page, before a search.
    var endTyping: () -> Void = {}

    var body: some ToolbarContent {
        ToolbarItem(placement: .barStart) {
            BarButton(
                title: String(localized: .contentsTitle), systemImage: "list.bullet",
                showsTitle: namesContents,
                action: book.openContents
            )
            .accessibilityIdentifier("contents-button")
        }
        #if os(macOS)
            // The bar has no title, which would hold the rest at its right end.
            if #available(macOS 26, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            } else {
                ToolbarItem(placement: .primaryAction) { Spacer() }
            }
        #endif
        if hasSearchAndNew {
            // An empty book has nothing to look for.
            if !book.snapshot.cheeses.isEmpty {
                SearchBarItem(book: book, search: search, endTyping: endTyping)
            }
            ToolbarItem(placement: .primaryAction) { NewCheeseButton(book: book) }
        }
        #if os(iOS)
            if hasSettings {
                ToolbarItem(placement: .primaryAction) { SettingsButton(book: book) }
            }
        #endif
    }
}

/// A button in the bar that shows its words beside its symbol, or its symbol only where the
/// words have no room.
struct BarButton: View {
    let title: String
    let systemImage: String
    let showsTitle: Bool
    /// Words that need more are cut short.
    var greatestWidth = CGFloat.infinity
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        if showsTitle {
            WordedBarButton(
                title: title, systemImage: systemImage, greatestWidth: greatestWidth,
                action: action
            )
        } else {
            Button(title, systemImage: systemImage, action: action).tint(theme.colors.ink)
        }
    }
}

/// A button in the bar that shows its words beside its symbol. iOS would leave the words of
/// a `Label` out, whatever its style.
private struct WordedBarButton: View {
    let title: String
    let systemImage: String
    let greatestWidth: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            WidthLimit(width: greatestWidth) {
                HStack(spacing: 5) {
                    Image(systemName: systemImage).accessibilityHidden(true)
                    Text(title).lineLimit(1)
                }
            }
        }
    }
}

/// As wide as its view would like to be, up to a limit. A bar asks its items how wide they
/// are without offering them a width, and a frame with a greatest width then limits nothing.
private struct WidthLimit: Layout {
    let width: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGSize {
        let offered = min(proposal.width ?? .infinity, width)
        return subviews[0].sizeThatFits(ProposedViewSize(width: offered, height: proposal.height))
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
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
