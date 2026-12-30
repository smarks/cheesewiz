import CheeseWizCore
import ImageIO
import SwiftUI
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import CheeseWiz

extension ImportedPhoto {
    /// A picture of one gray in any size, as the importer hands it over.
    static func made(width: Int, height: Int) throws -> ImportedPhoto {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        )
        let picture = try #require(context?.makeImage())
        let file = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(file, UTType.jpeg.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, picture, nil)
        try #require(CGImageDestinationFinalize(destination))
        return try read(file as Data)
    }

    /// Waits where it is called, for tests that make a photo in the middle of a sentence. The
    /// importer has a queue of its own, so it does not need the thread that waits.
    private static func read(_ file: Data) throws -> ImportedPhoto {
        let photo = Mutex<Result<ImportedPhoto, any Error>?>(nil)
        let isRead = DispatchSemaphore(value: 0)
        Task.detached {
            let result: Result<ImportedPhoto, any Error>
            do { result = .success(try await PhotoImporter().read(file)) } catch {
                result = .failure(error)
            }
            photo.withLock { $0 = result }
            isRead.signal()
        }
        isRead.wait()
        return try #require(photo.withLock { $0 }).get()
    }
}

extension TestOpenBook {
    /// Adds a photo with this picture for each caption, and gives them in that order.
    @discardableResult
    func addPhotos(
        _ captions: String..., to owner: PhotoOwner, picture: ImportedPhoto
    ) throws -> [Photo] {
        let photos = book.change { records in
            try captions.map { caption in
                let photo = try records.addPhoto(picture, to: owner)
                photo.caption = caption
                return photo
            }
        }
        return try #require(photos)
    }
}

/// A screen that opens the viewer the way the app's own do, and shows the photos the book has
/// at the moment.
struct ViewerPage: View {
    let book: OpenBook
    let cheese: Cheese
    /// Kept by the test, which can see the photo it is at and go to another.
    let opened: PhotoViewing
    @State private var viewing: PhotoViewing?

    var body: some View {
        Color.gray
            .viewsPhotos($viewing, of: book.snapshot.gallery(of: cheese), in: book)
            .task { viewing = opened }
    }
}

/// The Photos app as far as an export sees it. It can be held, as when it is slow, and has no
/// room for a photo called Rind.
actor PhotosAppStandIn {
    private(set) var received: [String: Data] = [:]
    private var isHeld: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(isHeld: Bool = false) { self.isHeld = isHeld }

    nonisolated func opened(to isAllowed: Bool = true) -> PhotoLibrary {
        PhotoLibrary { isAllowed } add: { try await self.add($0) }
    }

    private func add(_ file: URL) async throws {
        if isHeld { await withCheckedContinuation { waiting.append($0) } }
        if file.lastPathComponent == "Rind.heic" { throw CocoaError(.fileWriteOutOfSpace) }
        received[file.lastPathComponent] = try Data(contentsOf: file)
    }

    func letGo() {
        isHeld = false
        waiting.forEach { $0.resume() }
        waiting = []
    }
}
