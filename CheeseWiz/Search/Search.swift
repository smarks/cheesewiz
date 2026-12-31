import CheeseWizCore
import SwiftUI

/// The search on a cheese page. An object, because a text field goes on using the closures
/// it was given when its text last changed, and what they work has to be the search as it is.
@MainActor
@Observable
final class Search {
    /// On iPhone, whether the field and its rows have taken the screen.
    var isOpen = false
    var query = "" {
        didSet {
            guard query != oldValue else { return }
            picked = nil
            position.scrollTo(edge: .top)
        }
    }
    /// How far the rows are scrolled.
    var position = ScrollPosition(idType: Cheese.ID.self)
    /// The cheese the arrow keys have gone to. Until they are used it is nil, and the first
    /// row stands for it.
    private var picked: Cheese?

    /// Whether anything is typed that could be looked for or said to be missing.
    var hasQuery: Bool { !query.asQuery.isEmpty }

    /// The row that Return turns to. Nil when nothing was found.
    func pickedCheese(in results: [SearchResult]) -> Cheese? {
        results.first { $0.cheese == picked }?.cheese ?? results.first?.cheese
    }

    /// Goes some rows down, or up for a negative number, and stops at either end. The row is
    /// brought into sight.
    func movePick(by rows: Int, in results: [SearchResult]) {
        let current = pickedCheese(in: results)
        guard let row = results.firstIndex(where: { $0.cheese == current }) else { return }
        let cheese = results[min(max(row + rows, 0), results.count - 1)].cheese
        picked = cheese
        position.scrollTo(id: cheese.id)
    }

    func end() {
        isOpen = false
        query = ""
    }
}

extension String {
    /// What a field for searching has in it, without the spaces around it. Empty when that is
    /// nothing that could be looked for.
    var asQuery: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension OpenBook {
    /// Nil when nothing is typed, which is not the same as nothing found: the rows can be
    /// drawn once more after a search has ended.
    func results(of search: Search) -> Result<[SearchResult], Trouble>? {
        search.hasQuery ? reading.searchResults(for: search.query) : nil
    }

    /// Turns to a cheese that was found, which ends the search.
    func turn(to cheese: Cheese, ending search: Search) {
        search.end()
        turn(to: cheese)
    }
}
