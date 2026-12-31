import CheeseWizCore
import SwiftUI

/// The picture that stands for a cheese, small, beside its name in a list. The name says for
/// VoiceOver what it is of.
///
/// It is asked for by each row as the row is made, and not for the whole list at once, which
/// takes long in a large book.
struct CheesePicture: View {
    let book: OpenBook
    let cheese: Cheese
    @State private var photo: Photo?
    @ScaledMetric(relativeTo: .caption) private var side: CGFloat = 48

    var body: some View {
        Group {
            if let photo {
                PhotoThumbnail(photo: photo)
            } else {
                EmptyFrame { Spacer() }
            }
        }
        .frame(width: min(side, 80), height: min(side, 80))
        .accessibilityHidden(true)
        .onChange(of: ObjectIdentifier(book.reading), initial: true) {
            photo = book.snapshot.pagePhotos(of: cheese).defaultPhoto
        }
    }
}
