#if os(macOS)
    import AppKit
    import CheeseWizCore
    import Testing

    @testable import CheeseWiz

    /// The media area as a Mac window has it: thumbnails, picture and map side by side.
    @MainActor
    struct MacMediaAreaImageTests {
        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theMediaAreaIsDrawnWithItsPhotos(in appearance: NSAppearance.Name) async throws {
            let test = try TestOpenBook(cheeses: "Comté")
            let comte = try #require(test.book.lastPage)
            let files = try FixturePhotos.files().map { ChosenPhoto($0) }
            let imports = test.book.photoImports
            await imports.add(files, to: .cheese(comte), in: test.book).value
            // With the rows for one that was refused and for two that are on their way.
            imports.add([.neverComing(), .neverComing()], to: .cheese(comte), in: test.book)
            defer { imports.cancel(for: .cheese(comte)) }
            let photos = test.book.snapshot.pagePhotos(of: comte).all
            #expect(photos.count == 2)
            // Nothing waits for a thumbnail in a window that is drawn once and closed.
            for photo in photos { _ = await ThumbnailCache.shared.thumbnail(of: photo) }
            try MacPageImageTests().draw(
                test.book, in: appearance, named: "Mac photos \(appearance.rawValue)"
            )
        }
    }
#endif
