import CheeseWizCore
import SwiftUI

/// What the reader opens from a page or from Contents, works in, and comes back from.
/// `OpenBook.screens` holds the ones that are open.
enum Screen: Hashable {
    case photosOfCheese(Cheese)
    case photosOfRecipe(Recipe)
    case recipes(Cheese)
    case recipe(Recipe)
    case tastings(Cheese)
    case makes(Cheese)
    case batch(Batch)
    case deleted
    case settings
}

/// The view of each screen.
struct ScreenView: View {
    let book: OpenBook
    let screen: Screen

    var body: some View {
        switch screen {
        case .photosOfCheese(let cheese): CheesePhotosScreen(book: book, cheese: cheese)
        case .photosOfRecipe(let recipe): RecipePhotosScreen(book: book, recipe: recipe)
        case .recipes(let cheese): RecipesScreen(book: book, cheese: cheese)
        case .recipe(let recipe): RecipeScreen(book: book, recipe: recipe)
        case .tastings(let cheese): TastingsScreen(book: book, cheese: cheese)
        case .makes(let cheese): MakesScreen(book: book, cheese: cheese)
        case .batch(let batch): BatchScreen(book: book, batch: batch)
        case .deleted: DeletedScreen(book: book)
        case .settings: SettingsScreen(book: book)
        }
    }
}
