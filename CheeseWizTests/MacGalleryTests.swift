#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The galleries and the row of photos in a Mac window, worked with the keys and the mouse.
    @MainActor
    @Suite(.serialized)
    struct MacGalleryTests {
        private let test: TestOpenBook
        private let brie: Cheese
        private let comte: Cheese
        private var book: OpenBook { test.book }

        init() throws {
            test = try TestOpenBook(cheeses: "Brie", "Comté")
            brie = try #require(test.book.snapshot.cheeses.first)
            comte = try #require(test.book.snapshot.cheeses.last)
        }

        private func gallery(of cheese: Cheese) throws -> HostedView {
            try HostedView(
                NavigationStack { CheesePhotosScreen(book: book, cheese: cheese) },
                size: CGSize(width: 640, height: 700)
            )
        }

        @discardableResult
        private func addThree(to owner: PhotoOwner) throws -> [Photo] {
            try test.addPhotos(
                "Rind", "Wedge", "Board", to: owner, picture: .made(width: 60, height: 40)
            )
        }

        private func waitForPhotos(_ count: Int, in hosted: HostedView) async throws {
            try await hosted.wait(until: "\(count) photos are there") {
                hosted.window.elements("gallery-photo").count == count
            }
        }

        private func waitForState(_ state: String, in hosted: HostedView) async throws {
            try await hosted.wait(until: "the bar says \(state)") {
                hosted.window.elements("gallery-state").first?.value?.hasPrefix(state) == true
            }
        }

        private func choose(_ caption: String, in hosted: HostedView) async throws {
            let photo = hosted.window.elements("gallery-photo")
                .first { $0.label?.contains(caption) == true }
            try hosted.window.click(try #require(photo))
            try await waitForState("1 photo chosen", in: hosted)
        }

        // MARK: The keys

        /// One after the other, since a key was seen to go on doing what it did first.
        @Test func returnAndSpaceOpenTheChosenPhoto() async throws {
            try addThree(to: .cheese(brie))
            let hosted = try gallery(of: brie)
            defer { hosted.close() }
            try await waitForPhotos(3, in: hosted)
            for (key, caption) in [
                (PressedKey.enter, "Wedge"), (.space, "Rind"), (.enter, "Board"), (.space, "Wedge"),
            ] {
                try await choose(caption, in: hosted)
                // The last photo was chosen too, and the bar said the same of it.
                hosted.layOut()
                try hosted.window.press(key)
                try await hosted.wait(until: "the viewer is at \(caption)") {
                    hosted.window.attachedSheet?.elements("viewer-picture").first?.label == caption
                }
                try #require(hosted.window.attachedSheet).press(.escape)
                try await hosted.wait(until: "the viewer has closed") { !hosted.hasSheet }
            }
        }

        @Test func commandAChoosesAllAndDeleteAsksAndDeletes() async throws {
            let photos = try addThree(to: .cheese(brie))
            let hosted = try gallery(of: brie)
            defer { hosted.close() }
            try await waitForPhotos(3, in: hosted)
            // With none chosen, neither does anything.
            for key in [PressedKey.delete, .enter, .space] { try hosted.window.press(key) }
            try hosted.window.press(.selectAll)
            try await waitForState("3 photos chosen", in: hosted)
            #expect(!hosted.hasSheet)

            func buttons() -> [NSButton] {
                HostedView.views(NSButton.self, in: hosted.window.attachedSheet?.contentView)
            }
            for (answer, count) in [("Cancel", 3), ("Delete 3 photos", 0)] {
                try hosted.window.press(.delete)
                try await hosted.wait(until: "it asks, and offers to \(answer)") {
                    buttons().contains { $0.title == answer }
                }
                #expect(book.snapshot.gallery(of: brie).count == photos.count)
                buttons().first { $0.title == answer }?.performClick(nil)
                try await hosted.wait(until: "the question is gone") { !hosted.hasSheet }
                #expect(book.snapshot.gallery(of: brie).count == count)
            }
        }

        // MARK: The other places photos are shown

        @Test func aRecipesGalleryHasItsPhotos() async throws {
            let recipe = try #require(book.change { try $0.addRecipe(named: "Fondue", kind: .dish) })
            try addThree(to: .recipe(recipe))
            try addThree(to: .cheese(brie))
            let hosted = try HostedView(
                NavigationStack { RecipePhotosScreen(book: book, recipe: recipe) },
                size: CGSize(width: 640, height: 700)
            )
            defer { hosted.close() }
            try await waitForPhotos(3, in: hosted)
            try await choose("Wedge", in: hosted)
        }

        @Test func aPhotoOfARowOpensTheViewerAtIt() async throws {
            let tasting = try #require(book.change { try $0.addTasting(to: brie) })
            try addThree(to: .tasting(tasting))
            let hosted = try HostedView(
                PhotoStrip(book: book, owner: .tasting(tasting)).padding(20),
                size: CGSize(width: 640, height: 600)
            )
            defer { hosted.close() }
            try await hosted.wait(until: "three photos are there") {
                hosted.window.elements("strip-photo").count == 3
            }
            let second = hosted.window.elements("strip-photo")[1]
            try hosted.window.click(second)
            try await hosted.wait(until: "the viewer is at the second") {
                hosted.window.attachedSheet?.elements("viewer-position").first?.value == "2 of 3"
            }
            let shown = hosted.window.attachedSheet?.elements("viewer-picture").first?.label
            #expect(shown == second.label)
        }

        // MARK: What becomes of imports and exports

        /// Its page has one such row, where a cheese's page can have one for each tasting.
        @Test func theExportsAreToldOnARecipesPageAndNotWithEveryTasting() async throws {
            let recipe = try #require(book.change { try $0.addRecipe(named: "Fondue", kind: .dish) })
            let tasting = try #require(book.change { try $0.addTasting(to: brie) })
            let photos = try addThree(to: .recipe(recipe))
            let gallery = PhotoExports.Gallery(
                page: recipe.recordIdentifier, name: recipe.name, visit: UUID()
            )
            await book.photoExports.share(photos, from: gallery).value
            for (owner, count) in [(PhotoOwner.recipe(recipe), 1), (.tasting(tasting), 0)] {
                let hosted = try HostedView(
                    PhotoStrip(book: book, owner: owner).padding(20),
                    size: CGSize(width: 640, height: 300)
                )
                defer { hosted.close() }
                try await hosted.wait(until: "the row is there") {
                    !hosted.window.elements("add-photos").isEmpty
                }
                #expect(hosted.window.elements("photos-ready").count == count)
            }
        }

        @Test func whatBecameOfPhotosIsInSightHoweverFarTheGalleryIsScrolled() async throws {
            for _ in 1...20 { try addThree(to: .cheese(brie)) }
            let photos = book.snapshot.gallery(of: brie)
            let hosted = try gallery(of: brie)
            defer { hosted.close() }
            let scroller = try #require(
                hosted.views(PlatformScrollView.self).first { $0.heights.content > 1_000 }
            )
            for isAtEnd in [false, true] {
                if isAtEnd {
                    let (content, shown, _) = scroller.heights
                    scroller.scroll(toOffset: content - shown)
                    hosted.layOut()
                    #expect(scroller.heights.offset > 1_000)
                } else {
                    book.photoImports.refuseChoice(because: "It is gone.", for: .cheese(brie))
                    let elsewhere = PhotoExports.Gallery(
                        page: comte.recordIdentifier, name: "Comté", visit: UUID()
                    )
                    await book.photoExports.share([photos[0]], from: elsewhere).value
                    await book.photoExports.add(
                        [photos[0]], from: elsewhere, to: PhotosAppStandIn().opened(to: false)
                    ).value
                }
                let window = hosted.window
                let bar = try #require(window.elements("gallery-state").first).frame
                let top = try #require(NSScreen.screens.first).frame.maxY - window.frame.maxY
                for row in ["photo-refused", "photos-ready", "photos-exported"] {
                    try await hosted.wait(until: "\(row) is above the bar") {
                        let frame = window.elements(row).first?.frame
                        return frame.map { $0.minY > top && $0.maxY < bar.minY } ?? false
                    }
                }
            }
            #expect(
                hosted.window.elements("photos-ready").first?.value
                    == "1 photo of Comté is ready to share."
            )
        }

        /// The controls beside it still take clicks, so one on a disabled button would be seen.
        @Test func noExportCanBeAskedForWhileOneFromTheSamePageIsUnderWay() async throws {
            let photos = try addThree(to: .cheese(brie))
            let others = try addThree(to: .cheese(comte))
            let (first, second) = (PhotosAppStandIn(isHeld: true), PhotosAppStandIn(isHeld: true))
            func add(_ photos: [Photo], of cheese: Cheese, to app: PhotosAppStandIn) -> Task<Void, Never> {
                let gallery = PhotoExports.Gallery(
                    page: cheese.recordIdentifier, name: cheese.name, visit: UUID()
                )
                return book.photoExports.add(photos, from: gallery, to: app.opened())
            }
            let adding = add(photos, of: brie, to: first)
            let addingOthers = add(others, of: comte, to: second)
            let hosted = try gallery(of: brie)
            defer { hosted.close() }
            func names() -> [String] { book.photoExports.underWay.map(\.name) }
            func clickExport() throws {
                try hosted.window.click(#require(hosted.window.elements("export-photos").first))
            }
            try await waitForPhotos(3, in: hosted)
            try await choose("Rind", in: hosted)
            try clickExport()
            try hosted.window.press(.selectAll)
            try await waitForState("3 photos chosen", in: hosted)
            #expect(names() == ["Brie", "Comté"])

            // The export that is asked for now waits for the second, and its share sheet does
            // not open here, where the Mac's own list of services would.
            await first.letGo()
            await adding.value
            #expect(names() == ["Comté"])
            hosted.layOut()
            try clickExport()
            try await hosted.wait(until: "it is under way") { names() == ["Comté", "Brie"] }
            hosted.close()
            await second.letGo()
            await addingOthers.value
        }
    }
#endif
