import CheeseWizCore
import SwiftUI

/// Search in the bar of a cheese page: a box to type in or, where there is no room for one,
/// a button that opens the search over the page.
struct SearchBarItem: ToolbarContent {
    let book: OpenBook
    let search: Search
    /// Saves what was being typed on the page, so that it can be found.
    let endTyping: () -> Void
    @Environment(\.hasRoomForSearchBox) private var hasRoomForBox

    var body: some ToolbarContent {
        if !hasRoomForBox {
            ToolbarItem(placement: .primaryAction) {
                SearchButton(search: search, endTyping: endTyping)
            }
        } else if #available(iOS 26, macOS 26, *) {
            // Or it shares one capsule with the button beside it.
            box.sharedBackgroundVisibility(.hidden)
        } else {
            box
        }
    }

    private var box: ToolbarItem<(), SearchBox> {
        ToolbarItem(placement: .primaryAction) { SearchBox(book: book, search: search) }
    }
}

extension EnvironmentValues {
    /// A large iPhone on its side has the width, but not the height for rows under the box.
    var hasRoomForSearchBox: Bool {
        #if os(iOS)
            horizontalSizeClass == .regular && verticalSizeClass == .regular
        #else
            true
        #endif
    }
}

private struct SearchButton: View {
    let search: Search
    let endTyping: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(.searchTitle, systemImage: "magnifyingglass") {
            endTyping()
            search.isOpen = true
        }
        .tint(theme.colors.ink)
        .accessibilityIdentifier("search-button")
    }
}

/// The box, whose keys work the rows under it: the arrows pick one, Return turns to it, and
/// Escape ends the search.
private struct SearchBox: View {
    let book: OpenBook
    let search: Search
    @FocusState private var isFocused: Bool
    @Environment(\.announcer) private var announcer

    var body: some View {
        SearchField(query: query, focus: $isFocused)
            .frame(width: 210)
            .onChange(of: isFocused) {
                if isFocused { book.reading.prepareSearch() }
            }
            // Or the cursor comes back when the reader does.
            .onChange(of: book.screens.count) { isFocused = false }
            .onSubmit {
                if let picked { book.turn(to: picked, ending: search) }
            }
            .onKeyPress(.downArrow) { movePick(by: 1) }
            .onKeyPress(.upArrow) { movePick(by: -1) }
            .onKeyPress(.escape) {
                if search.query.isEmpty { return .ignored }
                search.end()
                return .handled
            }
    }

    /// The row that Return turns to is said here, where it changes. The rows could not be
    /// relied on to say it: `onChange` tells a view of one change in a frame, and two keys
    /// can come within one.
    private var query: Binding<String> {
        Binding {
            search.query
        } set: { words in
            let before = picked
            search.query = words
            if picked != before { sayPicked() }
        }
    }

    private var picked: Cheese? {
        guard case .success(let results) = book.results(of: search) else { return nil }
        return search.pickedCheese(in: results)
    }

    private func movePick(by rows: Int) -> KeyPress.Result {
        guard case .success(let results) = book.results(of: search), !results.isEmpty else {
            return .ignored
        }
        search.movePick(by: rows, in: results)
        sayPicked()
        return .handled
    }

    private func sayPicked() {
        if let picked { announcer.say(picked.displayName) }
    }
}
