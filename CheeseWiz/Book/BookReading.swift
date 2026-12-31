import CheeseWizCore

/// One reading of the book, with what the screens make of it that costs too much to make
/// for every redraw. Each is made when it is first asked for and kept until the book is
/// read again, after its next change.
@MainActor
final class BookReading {
    let snapshot: BookSnapshot

    private struct Listing: Hashable {
        let grouping: ContentsGrouping
        let filter: ContentsFilter
        let query: String
    }

    private var listings: [Listing: Result<ContentsListing, Trouble>] = [:]
    /// The Deleted list. It has the names in it, because the list may have to be drawn when
    /// a page on it is destroyed and the book could not be read again.
    private(set) lazy var deletedPages = DeletedPage.all(in: snapshot)
    private lazy var searchIndex = Self.result { try SearchIndex(snapshot) }
    private var lastHomeLists: (stars: HomeStars, lists: Result<HomeLists, Trouble>)?
    private var lastSearch: (query: String, results: Result<[SearchResult], Trouble>)?

    init(of snapshot: BookSnapshot) {
        self.snapshot = snapshot
    }

    /// With a query, only what a search for it finds. An empty one leaves everything.
    func contents(
        groupedBy grouping: ContentsGrouping,
        showing filter: ContentsFilter,
        matching query: String = ""
    ) -> Result<ContentsListing, Trouble> {
        let listing = Listing(grouping: grouping, filter: filter, query: query)
        if let made = listings[listing] { return made }
        let contents: Result<ContentsListing, Trouble>
        if query.isEmpty {
            contents = Self.result {
                ContentsListing(
                    groups: try snapshot.contents(groupedBy: grouping, showing: filter),
                    recipes: snapshot.recipes
                )
            }
        } else {
            contents = self.contents(groupedBy: grouping, showing: filter).flatMap { whole in
                searchResults(for: query).flatMap { found in
                    searchIndex.map { index in
                        whole.narrowed(
                            toResultsOf: query, cheeses: found,
                            recipes: index.recipes(named: query)
                        )
                    }
                }
            }
            // What was found for the letters before this one is not asked for again.
            listings = listings.filter { $0.key.query.isEmpty || $0.key.query == query }
        }
        listings[listing] = contents
        return contents
    }

    func homeLists(after stars: HomeStars) -> Result<HomeLists, Trouble> {
        if let lastHomeLists, lastHomeLists.stars == stars { return lastHomeLists.lists }
        let lists = Self.result { try HomeLists(of: snapshot, after: stars) }
        lastHomeLists = (stars, lists)
        return lists
    }

    /// Makes what a search reads, so that the first letter typed does not wait for it.
    func prepareSearch() { _ = searchIndex }

    func searchResults(for query: String) -> Result<[SearchResult], Trouble> {
        if let lastSearch, lastSearch.query == query { return lastSearch.results }
        let results = searchIndex.map { $0.results(for: query) }
        lastSearch = (query, results)
        return results
    }

    private static func result<Value>(_ work: () throws -> Value) -> Result<Value, Trouble> {
        Result(catching: work).mapError { Trouble(kind: .reading, error: $0) }
    }
}
