#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The gallery and the viewer in a Mac window, worked with a mouse, and drawn. It stands in
    /// for UI tests, as `MacWindowTests` does.
    @MainActor
    @Suite(.serialized)
    struct MacPhotoWindowTests {
        private let book: OpenBook
        private let brie: Cheese

        /// Brie has two photos, and one each on a tasting and a journal note.
        init() async throws {
            book = try FixtureBook.photos.open()
            brie = try #require(book.snapshot.cheeses.first)
            try await wait(until: "the photos are added") {
                book.snapshot.gallery(of: brie).count == 4
            }
            for photo in book.snapshot.gallery(of: brie) {
                _ = await ThumbnailCache.shared.thumbnail(of: photo)
            }
        }

        // MARK: The mouse

        @Test func theFullSizePictureIsShownAndZoomedByWheelAndDoubleClick() async throws {
            let photos = PhotoOrder.name.sorted(book.snapshot.gallery(of: brie))
            try #require(photos.map(\.caption) == ["A whole wheel", "Cut open", "With figs", ""])
            let hosted = try HostedView(
                PhotoViewer(
                    book: book, photos: photos, viewing: PhotoViewing(photos[0], among: photos)
                )
                // For a screen with half as many pixels it reads a reduced picture.
                .environment(\.displayScale, 2),
                size: CGSize(width: 900, height: 640)
            )
            defer { hosted.close() }
            try await hosted.wait(until: "the original has been read") {
                hosted.views(ZoomingView.self).first?.picture != nil
            }
            let picture = try #require(hosted.views(ZoomingView.self).first)
            #expect(picture.picture?.width == 1_200)
            #expect(picture.magnification == 1)

            picture.scrollWheel(with: try wheel(.line, by: 3))
            #expect(picture.magnification > 1)
            for _ in 1...20 { picture.scrollWheel(with: try wheel(.line, by: 3)) }
            #expect(picture.magnification == 6)
            for _ in 1...20 { picture.scrollWheel(with: try wheel(.line, by: -3)) }
            #expect(picture.magnification == 1)
            // Two fingers on a trackpad.
            picture.scrollWheel(with: try wheel(.pixel, by: 3))
            #expect(picture.magnification == 1)

            let middle = picture.convert(CGPoint(x: 200, y: 200), to: nil)
            let doubleClick = try hosted.window.mouse(.leftMouseDown, at: middle, count: 2)
            picture.mouseDown(with: doubleClick)
            #expect(picture.magnification == 2.5)
            picture.mouseDown(with: doubleClick)
            #expect(picture.magnification == 1)
        }

        @Test func aClickChoosesAPhotoAndADoubleClickOpensTheViewerAtIt() async throws {
            let hosted = try HostedView(
                NavigationStack { CheesePhotosScreen(book: book, cheese: brie) },
                size: CGSize(width: 640, height: 860)
            )
            defer { hosted.close() }
            let window = hosted.window
            func state() -> String { window.elements("gallery-state").first?.value ?? "" }
            try await hosted.wait(until: "the bar asks to choose first") {
                state().hasPrefix("Choose the photos")
            }
            // The second photo of the first row, whose thumbnails are nearly 200 points wide.
            let second = CGPoint(x: 320, y: 860 - 260)
            try window.click(at: second)
            try await hosted.wait(until: "it is chosen") { state().hasPrefix("1 photo chosen") }
            #expect(window.attachedSheet == nil)

            try window.click(at: second)
            try window.click(at: second, count: 2)
            try await hosted.wait(until: "the viewer is at the second photo") {
                window.attachedSheet?.elements("viewer-position").first?.value == "2 of 4"
            }
            #expect(window.attachedSheet?.elements("viewer-picture").first?.label == "Cut open")
            #expect(state().hasPrefix("1 photo chosen"))
        }

        /// The buttons for the last and the next photo have the bare arrow keys.
        @Test func theArrowKeysMoveTheCursorInACaptionAndTurnThePhotosOtherwise() async throws {
            let photos = PhotoOrder.name.sorted(book.snapshot.gallery(of: brie))
            let viewing = PhotoViewing(photos[1], among: photos)
            let window = NSWindow.showing(PhotoViewer(book: book, photos: photos, viewing: viewing))
            defer { window.close() }
            let caption = try await window.edit("photo-caption")
            let end = caption.selectedRange().location
            for key in [PressedKey.left, .left, .right] { try window.press(key) }
            #expect(caption.selectedRange().location == end - 1)
            #expect(viewing.current == photos[1].recordIdentifier)

            try await window.clickAtRest { window.elements("finish-photo-caption").first }
            try await wait { window.elements("finish-photo-caption").isEmpty }
            for (key, photo) in [(PressedKey.right, photos[2]), (.left, photos[1])] {
                try window.press(key)
                try await wait { viewing.current == photo.recordIdentifier }
            }
        }

        @Test(arguments: [640, 1100]) func backSaysWhereItLeadsHoweverNarrowTheWindow(
            width: Int
        ) async throws {
            book.turn(to: brie)
            let window = NSWindow.showing(
                BookRoot(opener: BookOpener { [book] in book }), width: CGFloat(width), height: 674
            )
            defer { window.close() }
            try await wait { window.elements("back-button").first?.label == "Back to Home" }
        }

        private func wheel(_ unit: CGScrollEventUnit, by distance: Int32) throws -> NSEvent {
            let event = CGEvent(
                scrollWheelEvent2Source: nil, units: unit, wheelCount: 1, wheel1: distance,
                wheel2: 0, wheel3: 0
            )
            return try #require(event.flatMap { NSEvent(cgEvent: $0) })
        }

        // MARK: Pictures, for looking at

        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theScreensAreDrawn(in appearance: NSAppearance.Name) async throws {
            let photos = PhotoOrder.dateTaken.sorted(book.snapshot.gallery(of: brie))
            let tasting = try #require(photos.compactMap(\.tasting).first)
            try await draw(
                NavigationStack { CheesePhotosScreen(book: book, cheese: brie) },
                in: appearance, named: "Mac gallery", size: CGSize(width: 760, height: 600)
            )
            try await draw(
                PhotoViewer(
                    book: book, photos: photos, viewing: PhotoViewing(photos[1], among: photos)
                ),
                in: appearance, named: "Mac viewer", size: CGSize(width: 900, height: 640)
            )
            try await draw(
                PhotoStrip(book: book, owner: .tasting(tasting)).padding(20),
                in: appearance, named: "Mac strip", size: CGSize(width: 500, height: 120)
            )
            // Files made ready while the reader went on to another cheese.
            let gallery = PhotoExports.Gallery(page: UUID(), name: "Comté", visit: UUID())
            await book.photoExports.share(photos, from: gallery).value
            await book.photoExports.add(
                photos, from: gallery, to: PhotosAppStandIn().opened(to: false)
            ).value
            try await draw(
                NavigationStack { CheesePhotosScreen(book: book, cheese: brie) },
                in: appearance, named: "Mac gallery with rows",
                size: CGSize(width: 760, height: 600)
            )
        }

        private func draw(
            _ view: some View, in appearance: NSAppearance.Name, named name: String, size: CGSize
        ) async throws {
            // As `BookRoot` has them around every screen.
            let colors = Theme.all[0].colors
            let hosted = try HostedView(
                view.background(colors.paper).foregroundStyle(colors.ink), size: size
            )
            defer { hosted.close() }
            hosted.window.appearance = NSAppearance(named: appearance)
            if name == "Mac viewer" {
                try await hosted.wait(until: "the original has been read") {
                    hosted.views(ZoomingView.self).first?.picture != nil
                }
            }
            hosted.layOut()
            let content = try #require(hosted.window.contentView)
            let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: bitmap)
            let image = try #require(bitmap.representation(using: .png, properties: [:]))
            Attachment.record(image, named: "\(name) \(appearance.rawValue).png")
        }
    }
#endif
