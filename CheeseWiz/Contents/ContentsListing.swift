import CheeseWizCore
import Foundation

/// What Contents lists of the book, as the reader has it arranged and narrowed.
struct ContentsListing {
    /// What was looked for, and what of it the list has.
    struct Search {
        let query: String
        /// How many of the cheeses found the list leaves out, because of what it is to show.
        let hiddenCount: Int
        fileprivate let results: [ObjectIdentifier: SearchResult]
    }

    let groups: [ContentsGroup]
    let recipes: [Recipe]
    /// How many cheeses are listed. One under two headings is one cheese.
    let cheeseCount: Int
    /// Nil while nothing is looked for.
    let search: Search?

    /// Everything, with nothing looked for.
    init(groups: [ContentsGroup], recipes: [Recipe]) {
        self.init(groups: groups, recipes: recipes, search: nil)
    }

    private init(groups: [ContentsGroup], recipes: [Recipe], search: Search?) {
        self.groups = groups
        self.recipes = recipes
        self.search = search
        cheeseCount = Self.cheeses(in: groups).count
    }

    /// The same list with only the cheeses and the recipes that a search has found.
    func narrowed(
        toResultsOf query: String, cheeses results: [SearchResult], recipes: [Recipe]
    ) -> ContentsListing {
        let found = Dictionary(
            results.map { (ObjectIdentifier($0.cheese), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let shown = Self.cheeses(in: groups)
        let hiddenCount = found.keys.count { !shown.contains($0) }
        return ContentsListing(
            groups: groups.compactMap { $0.keeping { found[ObjectIdentifier($0)] != nil } },
            recipes: recipes,
            search: Search(query: query, hiddenCount: hiddenCount, results: found)
        )
    }

    /// How a cheese was found. Nil while nothing is looked for.
    func result(for cheese: Cheese) -> SearchResult? {
        search?.results[ObjectIdentifier(cheese)]
    }

    private static func cheeses(in groups: [ContentsGroup]) -> Set<ObjectIdentifier> {
        Set(groups.lazy.flatMap(\.rows).map { ObjectIdentifier($0.cheese) })
    }
}

/// What Contents says above its list: how many cheeses are in it, or in the place of the list
/// why nothing is.
struct ContentsSummary: Equatable {
    let words: String
    /// What stands in the place of the list while no cheese is tasted, made or left to try.
    var wordsForNone: LocalizedStringResource?
    var nothing: Nothing?
    var offersToClearSearch = false

    /// Why a search leaves the list or the map empty.
    enum Nothing: Equatable {
        case inTheBook
        /// It finds only recipes, which the map does not show.
        case onTheMap
        /// It finds cheeses that would be there if every cheese was shown.
        case among(ContentsFilter)
    }

    var offersAllCheeses: Bool {
        if case .among = nothing { true } else { false }
    }
}

extension OpenBook {
    var contentsSummary: Result<ContentsSummary, Trouble> {
        contentsListing.map { listing in
            ContentsSummary(
                of: listing, arrangedAs: contents, inBookOf: snapshot.cheeses.count
            )
        }
    }
}

extension ContentsSummary {
    init(
        of listing: ContentsListing, arrangedAs contents: ContentsArrangement, inBookOf total: Int
    ) {
        let filter = contents.filter
        guard let search = listing.search else {
            words = String(
                localized: filter == .all
                    ? .contentsCount(total) : .contentsCountShown(listing.cheeseCount, total)
            )
            if listing.cheeseCount == 0 { wordsForNone = filter.emptyWords }
            return
        }
        offersToClearSearch = true
        let (count, query) = (listing.cheeseCount, search.query)
        if count == 0, let hidden = filter.words(hiding: search.hiddenCount, matching: query) {
            words = String(localized: hidden)
            nothing = .among(filter)
        } else if count == 0, listing.recipes.isEmpty {
            words = String(localized: .searchNothing(query))
            nothing = .inTheBook
        } else if count == 0, contents.layout == .atlas {
            words = String(localized: .contentsNoneFoundAtlas(query))
            nothing = .onTheMap
        } else if search.hiddenCount > 0 {
            words = String(
                localized: .contentsCountFoundShown(count, count + search.hiddenCount, query)
            )
        } else {
            let all = String(localized: .contentsCount(total))
            words = String(localized: .contentsCountFound(count, all, query))
        }
    }
}

extension ContentsFilter {
    /// What Contents says when it leaves out every cheese that a search has found. Nil when it
    /// leaves out none.
    fileprivate func words(hiding count: Int, matching query: String) -> LocalizedStringResource? {
        guard count > 0 else { return nil }
        return switch self {
        case .all: nil
        case .tasted:
            .contentsNoneFoundTasted(query, String(localized: .contentsHiddenTasted(count)))
        case .made: .contentsNoneFoundMade(query, String(localized: .contentsHiddenMade(count)))
        case .notYetTried:
            .contentsNoneFoundUntried(query, String(localized: .contentsHiddenUntried(count)))
        }
    }
}
