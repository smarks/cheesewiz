import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers

@testable import CheeseWizCore

/// Reading the full-size images back out of the book.
struct PhotoOriginalsTests {
    private let testBook: TestBook
    private let cheese: Cheese
    private let originals: PhotoOriginals

    init() throws {
        testBook = try TestBook()
        cheese = testBook.addCheese()
        originals = PhotoOriginals(container: testBook.container)
    }

    private func add(_ original: Data) throws -> UUID {
        let imported = ImportedPhoto(
            original: original, thumbnail: Data([1]), takenOn: nil, caption: "", credit: nil,
            latitude: nil, longitude: nil
        )
        let photo = try testBook.book.addPhoto(imported, to: .cheese(cheese))
        try testBook.book.save()
        return photo.recordIdentifier
    }

    private func picture(_ type: UTType = .jpeg, orientation: Int = 1) throws -> Data {
        try PhotoFixture(
            image: PhotoFixture.quarters(width: 600, height: 400), type: type,
            properties: [kCGImagePropertyOrientation: orientation]
        ).data()
    }

    private func size(of picture: CGImage) -> CGSize {
        CGSize(width: picture.width, height: picture.height)
    }

    @Test func aPictureIsReducedToWhatIsAskedForAndNeverEnlarged() async throws {
        let photo = try add(picture())
        let small = try await originals.picture(of: photo, longestSide: 300)
        #expect(size(of: small) == CGSize(width: 300, height: 200))
        let whole = try await originals.picture(of: photo, longestSide: 5_000)
        #expect(size(of: whole) == CGSize(width: 600, height: 400))
    }

    @Test func aPictureIsTurnedUpright() async throws {
        let photo = try add(picture(orientation: 6))
        let upright = try await originals.picture(of: photo, longestSide: 300)
        #expect(size(of: upright) == CGSize(width: 200, height: 300))
    }

    @Test(arguments: [(UTType.jpeg, "jpeg"), (.heic, "heic")])
    func aFileIsTheOneInTheBookWithTheEndingOfItsKind(
        type: UTType, pathExtension: String
    ) async throws {
        let data = try picture(type)
        _ = try add(picture())
        let name = "Rind \(UUID().uuidString)"
        let file = try await originals.write(add(data), named: name, into: .temporaryDirectory)
        defer { #expect(throws: Never.self) { try FileManager.default.removeItem(at: file) } }
        #expect(try Data(contentsOf: file) == data)
        #expect(file.lastPathComponent == "\(name).\(pathExtension)")
    }

    @Test func aPhotoWithNoOriginalHereIsToldFromOneThatCannotBeRead() async throws {
        let none = testBook.insert(Photo())
        none.assign(to: .cheese(cheese))
        let broken = try add(Data([1, 2, 3]))
        for (photo, error) in [
            (none.recordIdentifier, PhotoOriginalError.missing), (broken, .unreadable),
        ] {
            await #expect(throws: error) {
                try await originals.picture(of: photo, longestSide: 300)
            }
            await #expect(throws: error) {
                try await originals.write(photo, named: "Rind", into: .temporaryDirectory)
            }
        }
    }

    /// As when the reader goes through many photos faster than they can be read.
    @Test func onePassedOverIsNotRead() async throws {
        let photo = try add(picture())
        let reading = Task { [originals] in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await originals.picture(of: photo, longestSide: 300)
        }
        await #expect(throws: CancellationError.self) { try await reading.value }
    }
}
