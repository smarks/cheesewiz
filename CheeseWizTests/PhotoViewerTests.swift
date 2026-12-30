import CheeseWizCore
import SwiftUI
import Testing

@testable import CheeseWiz

/// The viewer on both systems, gone through by the photo it is at.
@MainActor
@Suite(.serialized)
struct PhotoViewerTests {
    private let test: TestOpenBook
    private let brie: Cheese
    private let photos: [Photo]
    private let viewing: PhotoViewing

    init() throws {
        test = try TestOpenBook(cheeses: "Brie")
        brie = try #require(test.book.lastPage)
        photos = try test.addPhotos(
            "A", "B", "C", "D", "E", to: .cheese(brie), picture: .made(width: 4_000, height: 3_000)
        )
        viewing = PhotoViewing(photos[1], among: photos)
    }

    private func viewer() throws -> HostedView {
        #if os(macOS)
            let size = CGSize(width: 900, height: 640)
        #else
            let size = CGSize(width: 402, height: 874)
        #endif
        return try HostedView(
            PhotoViewer(book: test.book, photos: photos, viewing: viewing), size: size
        )
    }

    /// How many photos may be held in more than their thumbnails. On iPhone and iPad SwiftUI
    /// was seen to keep one or two of the pages that were just left as they were.
    #if os(macOS)
        private let mostHeld = 1
    #else
        private let mostHeld = 3
    #endif

    /// The view in the window with the picture of the photo that is viewed, once it is read.
    private func viewed(in hosted: HostedView) -> ZoomingView? {
        hosted.views(ZoomingView.self).first { view in
            let middle = view.convert(view.bounds, to: nil).midX
            return (0..<hosted.window.frame.width).contains(middle)
        }
    }

    private func width(in hosted: HostedView) -> Int? { viewed(in: hosted)?.picture?.width }

    private func zoom(to scale: CGFloat, in hosted: HostedView) throws {
        let view = try #require(viewed(in: hosted))
        #if os(macOS)
            view.magnification = scale
        #else
            view.zoomScale = scale
        #endif
    }

    private func zoom(in hosted: HostedView) -> CGFloat? {
        #if os(macOS)
            viewed(in: hosted)?.magnification
        #else
            viewed(in: hosted)?.zoomScale
        #endif
    }

    @Test func largePicturesDoNotAddUpHoweverManyAreGoneThrough() async throws {
        let hosted = try viewer()
        defer { hosted.close() }
        for photo in photos + photos.reversed() {
            viewing.current = photo.recordIdentifier
            hosted.layOut()
            try await hosted.wait(until: "its picture is there") {
                width(in: hosted) != nil && hosted.views(ZoomingView.self).count <= mostHeld
            }
        }
    }

    @Test func allOfAPictureIsReadWhenItIsZoomedInAndLetGoAfterward() async throws {
        let hosted = try viewer()
        defer { hosted.close() }
        try await hosted.wait(until: "the reduced picture is there") { width(in: hosted) != nil }
        let reduced = try #require(width(in: hosted))
        #expect(reduced < 4_000)

        try zoom(to: 5, in: hosted)
        try await hosted.wait(until: "all of it is there") { width(in: hosted) == 4_000 }
        #expect(zoom(in: hosted) == 5, "the finer picture came at another size")
        try zoom(to: 1, in: hosted)
        try await hosted.wait(until: "it is let go") { width(in: hosted) == reduced }

        try zoom(to: 5, in: hosted)
        try await hosted.wait(until: "all of it is there again") { width(in: hosted) == 4_000 }
        viewing.current = photos[2].recordIdentifier
        try await hosted.wait(until: "the next has its reduced picture") {
            width(in: hosted) == reduced
        }
        #expect(zoom(in: hosted) == 1)
    }

    // MARK: Photos that go meanwhile

    @Test func aPhotoDeletedInAnotherWindowGivesWayToItsNeighbor() async throws {
        let hosted = try HostedView(
            ViewerPage(book: test.book, cheese: brie, opened: viewing),
            size: CGSize(width: 700, height: 600)
        )
        defer { hosted.close() }
        try await hosted.wait(until: "the viewer is open") { hosted.hasSheet }
        for (gone, next) in [(1, 2), (2, 3), (4, 3), (3, 0)] {
            test.book.change { try $0.delete(photos[gone]) }
            try await hosted.wait(until: "the viewer is at photo \(next)") {
                viewing.current == photos[next].recordIdentifier
            }
        }
        test.book.change { try $0.delete(photos[0]) }
        try await hosted.wait(until: "the viewer has closed") { !hosted.hasSheet }
    }
}

extension HostedView {
    /// Whether a sheet or a cover is open over the window.
    var hasSheet: Bool {
        #if os(macOS)
            window.attachedSheet != nil
        #else
            window.rootViewController?.presentedViewController != nil
        #endif
    }
}
