import CheeseWizCore
import SwiftUI

extension View {
    /// Lays the rows of a search over the page. On iPhone they take the screen.
    func searching(with search: Search, in book: OpenBook) -> some View {
        modifier(SearchOverPage(book: book, search: search))
    }
}

private struct SearchOverPage: ViewModifier {
    let book: OpenBook
    @Bindable var search: Search
    @Environment(\.theme) private var theme
    #if os(iOS)
        @Environment(\.hasRoomForSearchBox) private var hasRoomForBox
    #endif

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if search.hasQuery, !search.isOpen { panel }
            }
            #if os(iOS)
                .fullScreenCover(isPresented: $search.isOpen) {
                    SearchCover(book: book, search: search)
                }
                // An iPad window made narrow takes a search under way with it.
                .onChange(of: hasRoomForBox) {
                    if !hasRoomForBox, search.hasQuery { search.isOpen = true }
                }
            #endif
    }

    private var panel: some View {
        SearchResultsList(book: book, search: search, marksPick: true)
            .frame(maxWidth: 380)
            .background(theme.colors.paper, in: .rect(cornerRadius: theme.shapes.cornerRadius))
            .fieldOutline()
            .padding(theme.spacing.gap)
    }
}

#if os(iOS)
    /// The search on iPhone: the field, and under it the rows.
    private struct SearchCover: View {
        let book: OpenBook
        @Bindable var search: Search
        @FocusState private var isFocused: Bool
        @Environment(\.theme) private var theme

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                CoverHead(book: book, close: search.end) {
                    SearchField(query: $search.query, focus: $isFocused)
                } closer: {
                    Button(.cancel, action: search.end)
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("search-cancel")
                }
                .padding(.horizontal, theme.spacing.pageMargin.width)
                .padding(.vertical, theme.spacing.gap)
                PageRule()
                if search.hasQuery {
                    SearchResultsList(book: book, search: search, marksPick: false)
                } else {
                    ScrollView {
                        Text(.searchHint).quietInk().pageColumn()
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
            .scrollDismissesKeyboard(.immediately)
            .onAppear {
                isFocused = true
                book.reading.prepareSearch()
            }
            .accessibilityAction(.escape, search.end)
        }
    }
#endif
