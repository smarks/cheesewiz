#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing
    import UniformTypeIdentifiers

    @testable import CheeseWiz

    /// Pictures dropped on a page, and those taken with an iPhone from the File menu. The drags
    /// are made up here, and so are the calls that AppKit makes for them. Files that are only
    /// promised, as Photos and Safari do, cannot be made up: AppKit asks for them only in a
    /// drag of its own.
    @MainActor
    @Suite(.serialized)
    struct MacDropTests {
        private let test: TestOpenBook
        private let brie: Cheese
        private let tasting: Tasting

        init() throws {
            let test = try TestOpenBook(cheeses: "Brie")
            let brie = try #require(test.book.lastPage)
            tasting = try #require(test.book.change { try $0.addTasting(to: brie) })
            (self.test, self.brie) = (test, brie)
        }

        enum Place: CaseIterable {
            case picture
            case thumbnails
            case gallery
            case strip
        }

        private func host(_ place: Place) throws -> (HostedView, DropView) {
            let view: AnyView
            switch place {
            case .picture, .thumbnails: view = AnyView(MediaArea(book: test.book, cheese: brie))
            case .gallery:
                view = AnyView(NavigationStack { CheesePhotosScreen(book: test.book, cheese: brie) })
            case .strip: view = AnyView(PhotoStrip(book: test.book, owner: .tasting(tasting)))
            }
            let hosted = try HostedView(view, size: CGSize(width: 700, height: 500))
            // From the left: the thumbnails, then the picture.
            let targets = hosted.views(DropView.self)
                .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            #expect(targets.count == (place == .picture || place == .thumbnails ? 2 : 1))
            return (hosted, try #require(place == .picture ? targets.last : targets.first))
        }

        private func count(on place: Place) -> Int {
            place == .strip
                ? test.book.snapshot.photosInOrder(of: .tasting(tasting)).count
                : test.book.snapshot.pagePhotos(of: brie).all.count { $0.tasting == nil }
        }

        @Test(arguments: Place.allCases)
        func filesAreAddedWhereTheyAreDroppedAndATextIsRefusedByName(place: Place) async throws {
            let (hosted, target) = try host(place)
            defer { hosted.close() }
            let files = try FixturePhotos.files()
            let text = files[0].deletingLastPathComponent().appending(path: "Notes.txt")
            try Data("no picture".utf8).write(to: text)
            let drag = Drag(in: hosted.window) {
                $0.writeObjects([files[0], text, files[2]].map { $0 as NSURL })
            }
            #expect(target.draggingEntered(drag) == .copy)
            #expect(target.performDragOperation(drag))
            try await hosted.wait(until: "both are there") { count(on: place) == 2 }
            let owner = place == .strip ? PhotoOwner.tasting(tasting) : .cheese(brie)
            let refusals = test.book.photoImports.refusals(for: owner)
            #expect(refusals.map(\.message) == ["“Notes.txt” was not added."])
        }

        /// A browser gives the picture's address on the web too, which is no file.
        @Test func aPictureThatIsNoFileIsAdded() async throws {
            let (hosted, target) = try host(.picture)
            defer { hosted.close() }
            let picture = try #require(NSImage(contentsOf: FixturePhotos.files()[0]))
            let drag = Drag(in: hosted.window) { pasteboard in
                let item = NSPasteboardItem()
                item.setString("https://example.com/rind.jpg", forType: .URL)
                item.setData(picture.tiffRepresentation ?? Data(), forType: .tiff)
                pasteboard.writeObjects([item])
            }
            #expect(target.performDragOperation(drag))
            try await hosted.wait(until: "it is there") { count(on: .picture) == 1 }
            #expect(test.book.photoImports.refusals(for: .cheese(brie)).isEmpty)
        }

        @Test func aDropWithNothingInItIsTurnedDown() throws {
            let (hosted, target) = try host(.strip)
            defer { hosted.close() }
            let drag = Drag(in: hosted.window) { $0.writeObjects(["words" as NSString]) }
            #expect(!target.performDragOperation(drag))
            #expect(test.book.photoImports.countAtRisk == 0)
        }

        /// The small picture and the thumbnails lie unseen and disabled under an enlarged map.
        @Test(arguments: [true, false])
        func whatIsDisabledTakesNoDrops(isDisabled: Bool) throws {
            let page = MediaArea(book: test.book, cheese: brie).disabled(isDisabled)
            let hosted = try HostedView(page, size: CGSize(width: 700, height: 500))
            defer { hosted.close() }
            let targets = hosted.views(DropView.self)
            #expect(targets.count == 2)
            for target in targets { #expect(target.registeredDraggedTypes.isEmpty == isDisabled) }
        }

        @Test(arguments: Place.allCases)
        func aTargetIsOutlinedWhileSomethingIsHeldOverIt(place: Place) async throws {
            let (hosted, target) = try host(place)
            defer { hosted.close() }
            hosted.window.appearance = NSAppearance(named: .aqua)
            let accent = accentColor
            let before = try hosted.share(of: accent)
            func isOutlined() -> Bool { (try? hosted.share(of: accent)).map { $0 > before + 0.001 } ?? false }
            let file = try FixturePhotos.files()[0]
            let drag = Drag(in: hosted.window) { $0.writeObjects([file as NSURL]) }
            _ = target.draggingEntered(drag)
            try await hosted.wait(until: "it is outlined") { isOutlined() }
            try hosted.keepPicture(named: "Mac, held over the \(place)")
            target.draggingExited(drag)
            try await hosted.wait(until: "the outline is gone") { !isOutlined() }
            _ = target.draggingEntered(drag)
            try await hosted.wait(until: "it is outlined again") { isOutlined() }
            #expect(target.performDragOperation(drag))
            try await hosted.wait(until: "the drop has taken it off") {
                count(on: place) == 1 && !isOutlined()
            }
        }

        private var accentColor: (red: Int, green: Int, blue: Int) {
            let light = EnvironmentValues()
            let color = Theme.notebook.colors.accent.resolve(in: light).resolve(in: light)
            func byte(_ part: Float) -> Int { Int((part * 255).rounded()) }
            return (byte(color.red), byte(color.green), byte(color.blue))
        }

        // MARK: From an iPhone or iPad

        /// The File menu asks whoever has the keys who would take a picture. While no field is
        /// in use that is the window, which answers for nobody in it.
        @Test(arguments: [Place.picture, .gallery])
        func aPictureFromAnotherDeviceIsAddedThoughNoFieldIsInUse(place: Place) async throws {
            let (hosted, _) = try host(place)
            defer { hosted.close() }
            hosted.window.makeFirstResponder(nil)
            #expect(requestor(in: hosted.window) == nil)
            hosted.window.letItsPageAnswer()
            let requestor = try #require(requestor(in: hosted.window))

            let pasteboard = NSPasteboard(name: NSPasteboard.Name("Test-\(UUID().uuidString)"))
            defer { pasteboard.releaseGlobally() }
            pasteboard.declareTypes([Self.jpeg], owner: nil)
            pasteboard.setData(try Data(contentsOf: FixturePhotos.files()[0]), forType: Self.jpeg)
            #expect(requestor.readSelection?(from: pasteboard) == true)
            try await hosted.wait(until: "it is there") { count(on: place) == 1 }
        }

        /// A field in use keeps the cursor.
        @Test func theMenuTakesTheCursorFromNoField() throws {
            let hosted = try HostedView(
                TextField(text: .constant("Brie")) { Text(verbatim: "Name") },
                size: CGSize(width: 200, height: 60)
            )
            defer { hosted.close() }
            let field = try #require(hosted.views(NSTextField.self).first)
            hosted.window.makeFirstResponder(field)
            let cursor = hosted.window.firstResponder
            #expect(cursor is NSText)
            hosted.window.letItsPageAnswer()
            #expect(hosted.window.firstResponder === cursor)
        }

        @Test func theFileMenuOffersToImportFromADevice() throws {
            let menus = try #require(NSApp.mainMenu).items.compactMap(\.submenu)
            let identifiers = menus.flatMap(\.items).compactMap(\.identifier?.rawValue)
            #expect(identifiers.contains("NSMenuItemImportFromDeviceIdentifier"))
        }

        private static let jpeg = NSPasteboard.PasteboardType(UTType.jpeg.identifier)

        private func requestor(in window: NSWindow) -> (any NSServicesMenuRequestor)? {
            window.firstResponder?.validRequestor(forSendType: nil, returnType: Self.jpeg)
                as? any NSServicesMenuRequestor
        }
    }

    /// What AppKit tells a view of something that is dragged over it.
    @MainActor
    private final class Drag: NSObject, NSDraggingInfo {
        let draggingPasteboard: NSPasteboard
        let draggingDestinationWindow: NSWindow?
        let draggingSequenceNumber = Int.random(in: 1...(.max))

        init(in window: NSWindow, write: (NSPasteboard) -> Void) {
            let pasteboard = NSPasteboard(name: NSPasteboard.Name("Test-\(UUID().uuidString)"))
            pasteboard.clearContents()
            write(pasteboard)
            draggingPasteboard = pasteboard
            draggingDestinationWindow = window
        }

        let draggingSourceOperationMask: NSDragOperation = [.copy, .generic]
        let draggingLocation = NSPoint.zero
        let draggedImageLocation = NSPoint.zero
        let draggedImage: NSImage? = nil
        let draggingSource: Any? = nil
        var draggingFormation = NSDraggingFormation.default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        let springLoadingHighlight = NSSpringLoadingHighlight.none
        func slideDraggedImage(to screenPoint: NSPoint) {}
        func resetSpringLoading() {}
        func enumerateDraggingItems(
            options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
            searchOptions: [NSPasteboard.ReadingOptionKey: Any],
            using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
        ) {}
    }
#endif
