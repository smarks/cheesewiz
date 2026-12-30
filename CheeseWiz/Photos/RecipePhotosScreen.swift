import CheeseWizCore
import SwiftUI

/// Every photo of a recipe.
struct RecipePhotosScreen: View {
    let book: OpenBook
    let recipe: Recipe

    var body: some View {
        PhotoGallery(
            book: book,
            owner: .recipe(recipe),
            name: recipe.displayName,
            photos: book.snapshot.pagePhotos(of: recipe)
        ) { photo in
            book.change { try $0.setDefaultPhoto(photo, of: recipe) }
        }
    }
}
