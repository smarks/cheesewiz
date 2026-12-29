import Foundation
import SwiftData

/// Where a search found a word.
public enum SearchMatch: Hashable {
    case name
    /// An attribute value or a tag the page shows.
    case attribute(AttributeValue)
    case description
    /// The name or the text of a recipe linked to the cheese.
    case recipe(Recipe)
    case tasting(Tasting)
    case journalEntry(JournalEntry)

    /// The design's order of results: names first, then attributes and tags, the
    /// description, recipes, and last the logs.
    var tier: Int {
        switch self {
        case .name: 0
        case .attribute: 1
        case .description: 2
        case .recipe: 3
        case .tasting, .journalEntry: 4
        }
    }
}

/// One row of search results.
public struct SearchResult {
    public let cheese: Cheese
    /// Where each word of the query was found, at its first place in the design's order,
    /// each place once, best first. The row's "matched:" line reads from here.
    public let matches: [SearchMatch]
}

/// Everything search reads, folded once, so that each keystroke only compares text.
/// Make it when the search field is first typed into, from a snapshot of the book as it
/// is then, and again after any change to the book.
public struct SearchIndex {
    private struct Page {
        let cheese: Cheese
        /// Every place a word can be found, in the order they are tried.
        let places: [(match: SearchMatch, text: FoldedText)]
    }

    /// In page order.
    private let pages: [Page]

    public init(_ snapshot: BookSnapshot) throws {
        let context = snapshot.context
        var recipeTexts: [ObjectIdentifier: FoldedText] = [:]
        for recipe in snapshot.recipes {
            let text = [recipe.name, recipe.ingredients, recipe.steps].joined(separator: "\n")
            recipeTexts[ObjectIdentifier(recipe)] = FoldedText(folding: text)
        }
        var valueTexts: [ObjectIdentifier: FoldedText] = [:]
        let tastings = try Self.logs(Tasting.self, in: context, on: \.cheese, dated: \.date)
        let entries = try Self.logs(JournalEntry.self, in: context, on: \.cheese, dated: \.date)

        pages = snapshot.cheeses.map { cheese in
            var places: [(SearchMatch, FoldedText)] = [(.name, FoldedText(folding: cheese.name))]
            for entry in snapshot.entries(tickedOn: cheese) {
                let key = ObjectIdentifier(entry.value)
                let text = valueTexts[key] ?? FoldedText(folded: entry.foldedName)
                valueTexts[key] = text
                places.append((.attribute(entry.value), text))
            }
            places.append((.description, FoldedText(folding: cheese.about)))
            for recipe in snapshot.recipes(of: cheese) {
                if let text = recipeTexts[ObjectIdentifier(recipe)] { places.append((.recipe(recipe), text)) }
            }
            for tasting in tastings[ObjectIdentifier(cheese)] ?? [] {
                places.append((.tasting(tasting), FoldedText(folding: tasting.notes)))
            }
            for entry in entries[ObjectIdentifier(cheese)] ?? [] {
                places.append((.journalEntry(entry), FoldedText(folding: entry.text)))
            }
            return Page(cheese: cheese, places: places)
        }
    }

    /// The logs of one kind by the cheese each belongs to, newest first, read in one
    /// fetch. Asking each cheese for its logs would be a read apiece.
    private static func logs<Log: BookRecord>(
        _ model: Log.Type,
        in context: ModelContext,
        on cheese: KeyPath<Log, Cheese?>,
        dated date: KeyPath<Log, Date>
    ) throws -> [ObjectIdentifier: [Log]] {
        var ofCheeses: [ObjectIdentifier: [Log]] = [:]
        for log in LogOrder.newestFirst(try context.fetch(FetchDescriptor<Log>()), dated: date) {
            if let page = log[keyPath: cheese] {
                ofCheeses[ObjectIdentifier(page), default: []].append(log)
            }
        }
        return ofCheeses
    }

    /// The cheeses a query finds. A query is its words, with case and accents ignored. A
    /// cheese is found when each word appears somewhere in what search reads for it, and
    /// it is ranked by the last place, in the design's order, that it needed to find them
    /// all: a cheese with every word in its name comes before one that needed its tags.
    /// Within one rank the cheeses are in page order.
    public func results(for query: String) -> [SearchResult] {
        let words = NameFolding.fold(query).split(separator: " ").map { FoldedText(folded: $0) }
        var ranked: [(tier: Int, result: SearchResult)] = []
        for page in pages {
            var found: [SearchMatch] = []
            var everyWordFound = true
            for word in words {
                guard let place = page.places.first(where: { $0.text.contains(word) }) else {
                    everyWordFound = false
                    break
                }
                if !found.contains(place.match) { found.append(place.match) }
            }
            // A query with no word in it needed no place, and so finds nothing.
            guard everyWordFound, let lastNeeded = found.map(\.tier).max() else { continue }
            // Places are tried in the design's order, so sorting by tier keeps that order.
            let matches = found.sorted { $0.tier < $1.tier }
            ranked.append((lastNeeded, SearchResult(cheese: page.cheese, matches: matches)))
        }
        // The sort is stable in effect: pages are numbered as they come, in page order.
        return ranked.enumerated()
            .sorted { ($0.element.tier, $0.offset) < ($1.element.tier, $1.offset) }
            .map(\.element.result)
    }
}

/// Folded text held as bytes, so that looking for a word in it is one pass over memory.
struct FoldedText {
    private let bytes: ContiguousArray<UInt8>

    init(folding text: String) {
        self.init(folded: NameFolding.fold(text))
    }

    /// For text that `NameFolding` has already folded.
    init(folded: some StringProtocol) {
        bytes = ContiguousArray(folded.utf8)
    }

    /// Whether the word appears anywhere in the text. A word is never empty. UTF-8 cannot
    /// match from the middle of a character, so comparing bytes compares characters.
    func contains(_ word: FoldedText) -> Bool {
        bytes.withUnsafeBytes { text in
            word.bytes.withUnsafeBytes { wanted in
                guard let start = text.baseAddress, let wantedStart = wanted.baseAddress else {
                    return false
                }
                return memmem(start, text.count, wantedStart, wanted.count) != nil
            }
        }
    }
}
