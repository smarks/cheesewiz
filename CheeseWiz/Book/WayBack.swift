import CheeseWizCore
import Foundation

/// Where the reader has been: a place, with the screens that were open on top of it.
struct Stop {
    let place: Place
    var screens: [Screen] = []
    /// How Contents was arranged, if it was the place. A tag on a page arranges it anew.
    var arrangement: ContentsArrangement?

    var title: String { screens.last?.title ?? place.title }
}

/// What Back leads to from a screen, by its name, and how it goes there.
struct WayBack {
    let name: String
    let go: () -> Void
}

extension Place {
    var title: String {
        switch self {
        case .home: String(localized: .homeTitle)
        case .page(let cheese): cheese.displayName
        case .contents: String(localized: .contentsTitle)
        }
    }
}

extension Screen {
    /// The words that head the screen.
    var title: String {
        switch self {
        case .photosOfCheese(let cheese): String(localized: .photosTitle(cheese.displayName))
        case .photosOfRecipe(let recipe): String(localized: .photosTitle(recipe.displayName))
        case .recipes(let cheese): String(localized: .recipesTitle(cheese.displayName))
        case .recipe(let recipe): recipe.displayName
        case .tastings(let cheese): String(localized: .tastingTitle(cheese.displayName))
        case .makes(let cheese): String(localized: .batchListTitle(cheese.displayName))
        case .batch(let batch): String(localized: .batchTitle(batch.dayMade.formatted()))
        case .deleted: String(localized: .deletedTitle)
        case .settings: String(localized: .settingsTitle)
        }
    }

    /// Whether what the screen shows is still in the book, and not in Deleted.
    fileprivate func isAbout(whatIsIn snapshot: BookSnapshot) -> Bool {
        switch self {
        case .photosOfCheese(let cheese), .recipes(let cheese), .tastings(let cheese),
            .makes(let cheese):
            snapshot.pageNumber(of: cheese) != nil
        case .photosOfRecipe(let recipe), .recipe(let recipe):
            snapshot.recipes.contains(recipe)
        case .batch(let batch): batch.cheese.flatMap(snapshot.page(showing:)) != nil
        case .deleted, .settings: true
        }
    }
}

extension Stop {
    /// The stop with only the screens there is still something to show on. Nil when its page
    /// has gone, and the screens over it with that.
    func remaining(in snapshot: BookSnapshot) -> Stop? {
        if case .page(let cheese) = place, snapshot.pageNumber(of: cheese) == nil { return nil }
        var stop = self
        stop.screens.removeAll { !$0.isAbout(whatIsIn: snapshot) }
        return stop
    }
}
