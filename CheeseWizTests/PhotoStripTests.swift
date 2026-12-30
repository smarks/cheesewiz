import CheeseWizCore
import SwiftUI
import Testing

@testable import CheeseWiz

/// The row of photos that a tasting, a journal entry and a recipe have.
@MainActor
struct PhotoStripTests {
    @Test(arguments: [(DynamicTypeSize.large, ColorScheme.light), (.large, .dark), (.accessibility5, .light)])
    func theStripHasThePhotosOfItsOwnerAndNoOthers(
        typeSize: DynamicTypeSize, scheme: ColorScheme
    ) async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        let tasting = try #require(test.book.change { try $0.addTasting(to: brie) })
        let tastingWithNone = try #require(test.book.change { try $0.addTasting(to: brie) })
        let files = try FixturePhotos.files().map { ChosenPhoto($0) }
        let imports = test.book.photoImports
        await imports.add(files, to: .tasting(tasting), in: test.book).value
        await imports.add([files[0]], to: .cheese(brie), in: test.book).value
        for refusal in imports.refusals(for: .tasting(tasting)) { imports.dismiss(refusal) }
        // The other has one on its way, for the pictures.
        imports.add([.neverComing()], to: .tasting(tastingWithNone), in: test.book)
        defer { imports.cancel(for: .tasting(tastingWithNone)) }

        let theme = Theme.all[0]
        let hosted = try HostedView(
            VStack(spacing: 20) {
                PhotoStrip(book: test.book, owner: .tasting(tasting))
                PhotoStrip(book: test.book, owner: .tasting(tastingWithNone))
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.paper)
            .foregroundStyle(theme.colors.ink)
            .environment(\.dynamicTypeSize, typeSize)
            .environment(\.colorScheme, scheme),
            size: CGSize(width: 402, height: 420)
        )
        defer { hosted.close() }
        // Two of 72 points with 8 between them, and nothing for the strip with no photos.
        let rows = hosted.views(PlatformScrollView.self)
        #expect(rows.count == 1)
        #if os(iOS)
            #expect(rows.first?.contentSize == CGSize(width: 152, height: 72))
            let photos = test.book.snapshot.photosInOrder(of: .tasting(tasting))
            for photo in photos { _ = await ThumbnailCache.shared.thumbnail(of: photo) }
            hosted.layOut()
            let picture = UIGraphicsImageRenderer(bounds: hosted.window.bounds).image { _ in
                hosted.window.drawHierarchy(in: hosted.window.bounds, afterScreenUpdates: true)
            }
            Attachment.record(
                try #require(picture.pngData()), named: "Strip \(typeSize) \(scheme).png"
            )
        #endif
    }
}
