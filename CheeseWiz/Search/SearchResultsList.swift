import CheeseWizCore
import SwiftUI

/// What a search came to, no taller than it needs to be: rows, that nothing was found, or why
/// the book could not be searched.
struct SearchResultsList: View {
    let book: OpenBook
    @Bindable var search: Search
    /// Whether the row that Return would turn to is marked.
    let marksPick: Bool
    @State private var height: CGFloat = .infinity
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            Group {
                switch book.results(of: search) {
                case nil: EmptyView()
                case .success(let results) where results.isEmpty: NothingFound(search: search)
                case .success(let results): rows(results)
                case .failure(let trouble):
                    TroubleRow(trouble: trouble) { book.dealWith(trouble) }
                }
            }
            .padding(theme.spacing.gap)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollPosition($search.position)
        .frame(maxHeight: height)
    }

    /// The cheeses found, the best first. Choosing one turns to its page.
    private func rows(_ results: [SearchResult]) -> some View {
        let picked = marksPick ? search.pickedCheese(in: results) : nil
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(results, id: \.cheese.id) { result in
                SearchRow(
                    book: book,
                    words: SearchWords(result: result, query: search.query, kinds: book.kinds),
                    isPicked: result.cheese == picked
                ) {
                    book.turn(to: result.cheese, ending: search)
                }
            }
        }
        .scrollTargetLayout()
    }
}

private struct NothingFound: View {
    let search: Search
    @Environment(\.announcer) private var announcer

    var body: some View {
        Text(words)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("search-nothing")
            .onAppear { announcer.say(String(localized: words)) }
    }

    private var words: LocalizedStringResource {
        .searchNothing(search.query.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
