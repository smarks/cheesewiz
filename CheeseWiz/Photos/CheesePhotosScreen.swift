import CheeseWizCore
import SwiftUI

/// Every photo of a cheese, with those of its tastings and journals.
struct CheesePhotosScreen: View {
    let book: OpenBook
    let cheese: Cheese

    var body: some View {
        PhotoGallery(
            book: book,
            owner: .cheese(cheese),
            name: cheese.displayName,
            photos: book.snapshot.pagePhotos(of: cheese)
        ) { photo in
            book.change { try $0.setDefaultPhoto(photo, of: cheese) }
        }
    }
}
