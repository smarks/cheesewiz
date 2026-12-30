import CheeseWizCore
import SwiftUI

/// The photos of a recipe, a tasting or a journal entry in a row, with a way to add one.
/// Pressing one opens the viewer.
struct PhotoStrip: View {
    let book: OpenBook
    let owner: PhotoOwner
    @State private var source: PhotoSource?
    @State private var viewing: PhotoViewing?
    @Environment(\.theme) private var theme

    var body: some View {
        let photos = book.snapshot.photosInOrder(of: owner)
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            HStack(spacing: 8) {
                AddPhotosMenu(source: $source)
                    .menuStyle(.button)
                    .buttonStyle(PillButtonStyle())
                if photos.isEmpty {
                    Text(.pagePhotosNone).quietText()
                } else {
                    row(of: photos)
                }
            }
            PhotoImportRows(book: book, owner: owner)
            // Once on a page: tastings and journal notes stand there one under another.
            if case .recipe = owner { PhotoExportRows(exports: book.photoExports) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .takesDroppedPhotos(for: owner, in: book)
        .addsPhotos(from: $source, to: owner, in: book)
        .viewsPhotos($viewing, of: photos, in: book)
    }

    private func row(of photos: [Photo]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(photos, id: \.recordIdentifier) { photo in
                    Button {
                        viewing = PhotoViewing(photo, among: photos)
                    } label: {
                        PhotoThumbnail(photo: photo)
                            .frame(width: side, height: side)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text(.photosOpenHint))
                    .accessibilityIdentifier("strip-photo")
                }
            }
        }
        .frame(height: side)
    }

    private let side: CGFloat = 72
}
