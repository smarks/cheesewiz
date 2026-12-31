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
    }

    private var listings: [Listing: Result<[ContentsGroup], Trouble>] = [:]
    /// The Deleted list. It has the names in it, because the list may have to be drawn when
    /// a page on it is destroyed and the book could not be read again.
    private(set) lazy var deletedPages = DeletedPage.all(in: snapshot)
    private(set) lazy var homeLists = Self.result { try HomeLists(of: snapshot) }
    private lazy var searchIndex = Self.result { try SearchIndex(snapshot) }
    private var lastSearch: (query: String, results: Result<[SearchResult], Trouble>)?

    init(of snapshot: BookSnapshot) {
        self.snapshot = snapshot
    }

    func contents(
        groupedBy grouping: ContentsGrouping,
        showing filter: ContentsFilter
    ) -> Result<[ContentsGroup], Trouble> {
        let listing = Listing(grouping: grouping, filter: filter)
        if let made = listings[listing] { return made }
        let groups = Self.result { try snapshot.contents(groupedBy: grouping, showing: filter) }
        listings[listing] = groups
        return groups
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
