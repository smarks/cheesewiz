import CheeseWizCore
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers

@testable import CheeseWiz
@testable import CheeseWizCore

/// Which of a photo's two pictures a page draws, told by their colors.
@MainActor
struct PagePictureTests {
    private static let ofThumbnail = (red: 20, green: 200, blue: 60)
    private static let ofOriginal = (red: 30, green: 60, blue: 230)

    @Test(arguments: [402.0, 760]) func thePageDrawsTheThumbnailAndNotTheOriginal(
        width: Double
    ) async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        try test.book.add(photo(), to: .cheese(brie))
        let hosted = try HostedView(
            MediaArea(book: test.book, cheese: brie), size: CGSize(width: width, height: 560)
        )
        defer { hosted.close() }
        try await hosted.wait(until: "the picture is drawn") {
            (try? hosted.share(of: Self.ofThumbnail)).map { $0 > 0.1 } ?? false
        }
        #expect(try hosted.share(of: Self.ofOriginal) < 0.001)
    }

    /// The reader has chosen no picture, and the first photo added stands for the page
    /// everywhere, as it does on the page itself.
    @Test func aPhotoTheReaderAddedIsThePictureInSearch() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        try test.book.add(photo(), to: .cheese(brie))
        let result = try #require(test.book.reading.searchResults(for: "brie").get().first)
        let words = SearchWords(result: result, query: "brie", kinds: test.book.kinds)
        try await expectThePicture(
            on: SearchRow(book: test.book, words: words, isPicked: false) {},
            size: CGSize(width: 402, height: 80)
        )
    }

    @Test func aPhotoTheReaderAddedIsThePictureOfARecipe() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        let recipe = try #require(
            test.book.change { try $0.addRecipe(named: "Fondue", kind: .dish, for: brie) }
        )
        try test.book.add(photo(), to: .recipe(recipe))
        let size = CGSize(width: 402, height: 800)
        try await expectThePicture(on: RecipeScreen(book: test.book, recipe: recipe), size: size)
        try await expectThePicture(on: RecipesScreen(book: test.book, cheese: brie), size: size)
    }

    /// The photo in a recipe's row of photos takes about a hundredth of the screen.
    private func expectThePicture(on screen: some View, size: CGSize) async throws {
        let hosted = try HostedView(screen, size: size)
        defer { hosted.close() }
        try await hosted.wait(until: "the picture is drawn") {
            (try? hosted.share(of: Self.ofThumbnail)).map { $0 > 0.04 } ?? false
        }
    }

    private func photo() throws -> ImportedPhoto {
        ImportedPhoto(
            original: try picture(of: Self.ofOriginal), thumbnail: try picture(of: Self.ofThumbnail),
            takenOn: nil, caption: "Rind", credit: nil, latitude: nil, longitude: nil
        )
    }

    private func picture(of color: (red: Int, green: Int, blue: Int)) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let drawing = CGContext(
            data: nil, width: 600, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
        let context = try #require(drawing)
        context.setFillColor(
            CGColor(
                srgbRed: Double(color.red) / 255, green: Double(color.green) / 255,
                blue: Double(color.blue) / 255, alpha: 1
            )
        )
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 300))
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }
}
