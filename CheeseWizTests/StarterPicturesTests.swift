import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// The photos that come with the app, in the book of a new install.
@MainActor
struct StarterPicturesTests {
    @Test func everyCheeseButTwoOpensWithAPictureAndItsCredit() async throws {
        let install = try Install()
        let book = try install.launch()
        #expect(book.troubles.isEmpty)
        var without: [String] = []
        for cheese in book.snapshot.cheeses {
            guard let photo = book.snapshot.pagePhotos(of: cheese).defaultPhoto else {
                without.append(cheese.name)
                continue
            }
            guard case .image = await ThumbnailCache.shared.thumbnail(of: photo) else {
                Issue.record("the picture of \(cheese.name) cannot be drawn")
                continue
            }
            let credit = try #require(photo.starterCredit, "\(cheese.name)")
            #expect(credit.contains(try #require(photo.credit)))
            #expect(credit.contains(try #require(photo.license)))
            #expect(photo.original?.imageData != nil, "\(cheese.name)")
        }
        #expect(without == ["Havarti", "Queso fresco"])
    }

    #if os(macOS)
        /// The licenses ask for it. On iOS a UI test looks for it.
        @Test func thePageHasTheCreditUnderItsPicture() async throws {
            let install = try Install()
            // Its files go with it.
            defer { withExtendedLifetime(install) {} }
            let book = try install.launch()
            let cheese = try #require(book.snapshot.cheeses.first)
            let photo = try #require(book.snapshot.pagePhotos(of: cheese).defaultPhoto)
            let hosted = try HostedView(
                MediaArea(book: book, cheese: cheese), size: CGSize(width: 640, height: 500)
            )
            defer { hosted.close() }
            func credit() -> SpokenElement? {
                SpokenElement.all().first { $0.identifier == "photo-credit" }
            }
            try await hosted.wait(until: "the credit is there") { credit() != nil }
            let words = try #require(credit()?.value ?? credit()?.label)
            #expect(words.contains(try #require(photo.credit)))
            #expect(words.contains(try #require(photo.license)))
        }
    #endif

    @Test func aDeletedPictureStaysDeletedAndAnotherStandsForThePage() throws {
        let install = try Install()
        let book = try install.launch()
        let two = try #require(
            book.snapshot.cheeses.first { book.snapshot.pagePhotos(of: $0).all.count == 2 }
        )
        let identifier = two.recordIdentifier
        let photos = book.snapshot.pagePhotos(of: two)
        let (deleted, left) = (photos.all[0], photos.all[1].recordIdentifier)
        #expect(photos.defaultPhoto === deleted)
        book.change { try $0.delete(deleted) }

        for _ in 1...2 {
            let later = try install.launch()
            let page = try #require(
                later.snapshot.cheeses.first { $0.recordIdentifier == identifier }
            )
            let photos = later.snapshot.pagePhotos(of: page)
            #expect(photos.all.map(\.recordIdentifier) == [left])
            #expect(photos.defaultPhoto?.recordIdentifier == left)
            #expect(later.troubles.isEmpty)
        }
    }
}

/// A device the app has just been put on.
@MainActor
private final class Install {
    private let folder = URL.temporaryDirectory
        .appending(path: "CheeseWizTests-\(UUID().uuidString)")
    private let defaults: UserDefaults

    init() throws {
        defaults = try TestOpenBook.emptyDefaults()
    }

    func launch() throws -> OpenBook {
        try OpenBook.atLaunch(
            arguments: ["CheeseWiz"], applicationSupport: folder, defaults: defaults
        )
    }

    deinit {
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            Issue.record(error)
        }
    }
}
