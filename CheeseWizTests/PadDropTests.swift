#if os(iOS)
    import CheeseWizCore
    import SwiftUI
    import Testing
    import UniformTypeIdentifiers

    @testable import CheeseWiz

    /// Pictures dropped on a page on iPad. The drags are made up here, and so are the calls
    /// that UIKit makes for them.
    @MainActor
    @Suite(.serialized)
    struct PadDropTests {
        enum Place: CaseIterable {
            case page
            case gallery
            case strip
        }

        private let test: TestOpenBook
        private let brie: Cheese
        private let tasting: Tasting

        init() throws {
            let test = try TestOpenBook(cheeses: "Brie")
            let brie = try #require(test.book.lastPage)
            tasting = try #require(test.book.change { try $0.addTasting(to: brie) })
            (self.test, self.brie) = (test, brie)
        }

        private func host(_ place: Place) throws -> HostedView {
            let view: AnyView =
                switch place {
                case .page: AnyView(MediaArea(book: test.book, cheese: brie))
                case .gallery:
                    AnyView(NavigationStack { CheesePhotosScreen(book: test.book, cheese: brie) })
                case .strip: AnyView(PhotoStrip(book: test.book, owner: .tasting(tasting)))
                }
            return try HostedView(view, size: CGSize(width: 402, height: 600))
        }

        /// In the middle of the page's picture, among the gallery's photos, and on the strip,
        /// which is in the middle of its window.
        private func drag(over hosted: HostedView, at place: Place, _ files: [NSItemProvider]) -> Drag {
            Drag(files, at: CGPoint(x: 201, y: place == .strip ? 300 : 150), in: hosted.window)
        }

        /// On iPhone, where there is no room to drag from one app to another, nothing is taken.
        /// It is one test for both, since the gate lets no test be skipped.
        @Test(arguments: Place.allCases)
        func filesDroppedOnIPadAreAddedAndATextIsRefused(place: Place) async throws {
            let hosted = try host(place)
            defer { hosted.close() }
            let files = try FixturePhotos.files()
            let drag = drag(
                over: hosted, at: place,
                try [files[0], files[2]].map { try #require(NSItemProvider(contentsOf: $0)) }
                    + [NSItemProvider(object: "words" as NSString)]
            )
            guard UIDevice.current.userInterfaceIdiom == .pad else {
                #expect(hosted.interaction(taking: drag) == nil)
                return
            }
            let interaction = try #require(hosted.interaction(taking: drag))
            interaction.delegate?.dropInteraction?(interaction, performDrop: drag)
            let owner = place == .strip ? PhotoOwner.tasting(tasting) : .cheese(brie)
            try await hosted.wait(until: "both are there") {
                test.book.snapshot.photosInOrder(of: owner).count == 2
            }
            let imports = test.book.photoImports
            try await hosted.wait(until: "the text is refused") { !imports.refusals(for: owner).isEmpty }
            #expect(
                imports.refusals(for: owner).map(\.reason)
                    == ["It is not a kind of picture this app can read."])
        }

    }

    extension HostedView {
        /// The part of the window that takes this drag, as UIKit asks for it.
        fileprivate func interaction(taking drag: Drag) -> UIDropInteraction? {
            views(UIView.self).flatMap(\.interactions).compactMap { $0 as? UIDropInteraction }
                .first { interaction in
                    // One that does not answer whether it can handle a drag gets each.
                    guard let delegate = interaction.delegate,
                        delegate.dropInteraction?(interaction, canHandle: drag) != false
                    else { return false }
                    delegate.dropInteraction?(interaction, sessionDidEnter: drag)
                    let proposal = delegate.dropInteraction?(interaction, sessionDidUpdate: drag)
                    return proposal?.operation == .copy
                }
        }
    }

    /// What UIKit tells of something that is dragged over a window.
    private final class Drag: NSObject, UIDropSession {
        let items: [UIDragItem]
        let progress = Progress()
        private let point: CGPoint
        private let window: UIWindow

        init(_ providers: [NSItemProvider], at point: CGPoint, in window: UIWindow) {
            items = providers.map(UIDragItem.init)
            self.point = point
            self.window = window
        }

        func location(in view: UIView) -> CGPoint { view.convert(point, from: window) }

        let localDragSession: (any UIDragSession)? = nil
        var progressIndicatorStyle = UIDropSessionProgressIndicatorStyle.none
        let allowsMoveOperation = false
        let isRestrictedToDraggingApplication = false

        func hasItemsConforming(toTypeIdentifiers identifiers: [String]) -> Bool {
            items.contains { item in
                identifiers.contains { item.itemProvider.hasItemConformingToTypeIdentifier($0) }
            }
        }

        func canLoadObjects(ofClass kind: any NSItemProviderReading.Type) -> Bool {
            items.contains { $0.itemProvider.canLoadObject(ofClass: kind) }
        }

        func loadObjects(
            ofClass kind: any NSItemProviderReading.Type,
            completion: @escaping ([any NSItemProviderReading]) -> Void
        ) -> Progress { progress }
    }
#endif
