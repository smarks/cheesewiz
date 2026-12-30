import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import CheeseWizCore

extension PhotoImporter {
    /// Something else where it would read a file.
    fileprivate func perform(_ work: @Sendable () -> Void) { work() }
}

/// What becomes of the picture.
extension PhotoTests {
    /// With a cap low enough that small pictures, quick to make, exceed it.
    private func importer(cappedAt cap: Int) -> PhotoImporter {
        var settings = PhotoImporter.Settings()
        settings.longestOriginalSide = cap
        return PhotoImporter(settings: settings)
    }

    // MARK: The original

    @Test(arguments: [UTType.jpeg, .heic, .png, .tiff])
    func fileOverTheCapIsReducedToIt(type: UTType) async throws {
        var fixture = try PhotoFixture(
            image: PhotoFixture.quarters(width: 600, height: 400), type: type,
            properties: PhotoFixture.camera
        )
        fixture.properties[kCGImagePropertyOrientation] = 6
        let photo = try await importer(cappedAt: 300).read(fixture.data())
        let original = try OpenedPhoto(photo.original)
        #expect(original.type == UTType.heic.identifier)
        #expect(original.width == 300)
        #expect(original.height == 200)
        #expect(try original.quarters() == "BRYG")
        let date = original.property(
            kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal
        )
        #expect(date as? String == "2023:06:14 10:22:03")
    }

    @Test func capIs4096PixelsOnTheLongerSide() async throws {
        let over = try PhotoFixture(image: PhotoFixture.quarters(width: 1000, height: 4100)).data()
        let reduced = try await OpenedPhoto(importer.read(over).original)
        #expect(reduced.height == 4096)
        #expect(reduced.width == 999)
        let atCap = try PhotoFixture(image: PhotoFixture.quarters(width: 4096, height: 40)).data()
        let kept = try await OpenedPhoto(importer.read(atCap).original)
        #expect(kept.width == 4096)
        #expect(kept.height == 40)
    }

    @Test func everyFormatBecomesHEICAtItsOwnSize() async throws {
        let picture = try PhotoFixture.quarters(width: 64, height: 48)
        let files = try [UTType.jpeg, .heic, .png, .tiff, .gif].map {
            try PhotoFixture(image: picture, type: $0).data()
        }
        for file in files + [try PhotoFixture.avif(), PhotoFixture.webP(width: 64, height: 48)] {
            let original = try await OpenedPhoto(importer.read(file).original)
            #expect(original.type == UTType.heic.identifier)
            #expect(original.width == 64)
            #expect(original.height == 48)
        }
    }

    // The iOS simulator does not write pictures with 10 bits a channel as it decodes them.
    #if !targetEnvironment(simulator)
        @Test func highDynamicRangeSurvivesTheReduction() async throws {
            let file = try PhotoFixture(
                image: PhotoFixture.flat(
                    (0.75, 0.75, 0.75), width: 600, height: 400,
                    space: CGColorSpace.itur_2100_HLG, bitsPerComponent: 16
                ),
                type: .heic
            ).data()
            let original = try await OpenedPhoto(importer(cappedAt: 300).read(file).original)
            #expect(original.properties[kCGImagePropertyDepth] as? Int == 10)
            #expect(try original.image().colorSpace.map(CGColorSpaceUsesITUR_2100TF) == true)
        }
    #endif

    /// No system writes HEIC in the inks of a printer at 16 bits a channel.
    @Test func pictureThatHEICHasNoRoomForIsStoredPlainly() throws {
        let image = try PhotoFixture.redrawn(
            PhotoFixture.flat((1, 1, 1), width: 60, height: 40),
            space: CGColorSpace.genericCMYK, bitsPerComponent: 16
        )
        #expect(PhotoRendering.encoded(image, as: .heic, quality: 0.8, properties: [:]) == nil)
        let original = try OpenedPhoto(
            PhotoRendering.heic(image, quality: 0.8, properties: [:], gainMap: nil)
        )
        #expect(original.width == 60)
        #expect(try original.color(across: 0.5, down: 0.5).allSatisfy { $0 > 0.95 })
    }

    /// The iOS simulator writes no ISO gain map. One without its metadata, which no system
    /// writes, stands in for that.
    @Test func gainMapThatCannotBeWrittenDoesNotCostThePhoto() throws {
        let picture = try PhotoFixture.quarters(width: 60, height: 40, bitsPerComponent: 16)
        let gainMap = PhotoFixture.GainMap.iso
        var info = try PhotoFixture.info(for: gainMap, width: 30, height: 20)
        info[kCGImageAuxiliaryDataInfoMetadata] = CGImageMetadataCreateMutable()
        let unwritable = try #require(GainMap(kind: gainMap.kind, info: info, properties: [:]))
        #expect(
            PhotoRendering.encoded(
                picture, as: .heic, quality: 0.8, properties: [:], gainMap: unwritable
            ) == nil
        )
        let file = try PhotoRendering.heic(
            picture, quality: 0.8, properties: [:], gainMap: unwritable
        )
        let opened = try OpenedPhoto(file)
        #expect(try opened.quarters() == "RGBY")
        // Only the map is given up, not the depth of color as well.
        #expect(opened.properties[kCGImagePropertyDepth] as? Int == 10)
    }

    // MARK: Both images

    /// Each orientation, and the quarters as a person sees them.
    private static let orientations = [
        (1, "RGBY"), (2, "GRYB"), (3, "YBGR"), (4, "BYRG"),
        (5, "RBGY"), (6, "BRYG"), (7, "YGBR"), (8, "GYRB"),
    ]

    @Test(arguments: orientations, [UTType.jpeg, .heic, .png, .tiff])
    func bothImagesAreTheRightWayUp(
        orientation: (value: Int, seen: String), type: UTType
    ) async throws {
        // The exposure data matters: with it, ImageIO forgets to turn some PNG files.
        var properties = PhotoFixture.camera
        properties[kCGImagePropertyOrientation] = orientation.value
        let file = try PhotoFixture(
            image: PhotoFixture.quarters(width: 600, height: 400), type: type,
            properties: properties
        ).data()
        let reducing = importer(cappedAt: 300)
        for (importer, width, height) in [(importer, 600, 400), (reducing, 300, 200)] {
            let photo = try await importer.read(file)
            #expect(try OpenedPhoto(photo.original).quarters() == orientation.seen)
            let thumbnail = try OpenedPhoto(photo.thumbnail)
            #expect(try thumbnail.quarters() == orientation.seen)
            #expect(thumbnail.orientation ?? 1 == 1)
            let isTurned = orientation.value > 4
            #expect(thumbnail.width == (isTurned ? height : width))
            #expect(thumbnail.height == (isTurned ? width : height))
        }
    }

    /// These two can also say in a box of their own which way up they are.
    @Test func pictureTurnedByItsFileIsTheRightWayUp() async throws {
        let heic = try PhotoFixture(
            image: PhotoFixture.quarters(width: 64, height: 48), type: .heic,
            properties: [kCGImagePropertyOrientation: 6]
        ).data()
        for file in [heic, try PhotoFixture.avif()] {
            let quarterTurns = try #require(file.range(of: Data("irot".utf8))).upperBound
            for (count, seen) in ["RGBY", "GYRB", "YBGR", "BRYG"].enumerated() {
                var turned = file
                turned[quarterTurns] = UInt8(count)
                let photo = try await importer.read(turned)
                #expect(try OpenedPhoto(photo.original).quarters() == seen)
                #expect(try OpenedPhoto(photo.thumbnail).quarters() == seen)
            }
        }
    }

    @Test(arguments: [UTType.jpeg, .heic, .tiff], [8, 16])
    func wideGamutColorDoesNotShift(type: UTType, bitsPerComponent: Int) async throws {
        // Out of reach of sRGB, where the nearest red is 0.92, 0.20, 0.14 in Display P3.
        let file = try PhotoFixture(
            image: PhotoFixture.flat(
                (1, 0, 0), space: CGColorSpace.displayP3, bitsPerComponent: bitsPerComponent
            ),
            type: type
        ).data()
        for importer in [importer, importer(cappedAt: 150)] {
            let photo = try await importer.read(file)
            for image in [photo.original, photo.thumbnail] {
                let color = try OpenedPhoto(image).color(across: 0.5, down: 0.5)
                #expect(color[0] > 0.98)
                #expect(color[1] < 0.03)
                #expect(color[2] < 0.03)
            }
        }
    }

    @Test func thumbnailCarriesAStandardProfileWhateverTheFileHas() async throws {
        let spaces = [
            (CGColorSpace.sRGB, CGColorSpace.sRGB),
            (CGColorSpace.displayP3, CGColorSpace.displayP3),
            (CGColorSpace.rommrgb, CGColorSpace.displayP3),
        ]
        for (space, expected) in spaces {
            let file = try PhotoFixture(
                image: PhotoFixture.flat((0.5, 0.5, 0.5), space: space), type: .tiff
            ).data()
            let thumbnail = try await OpenedPhoto(importer.read(file).thumbnail)
            #expect(try thumbnail.image().colorSpace?.name == expected)
        }
    }

    @Test(arguments: [0.0, 1.0], [UTType.png, .heic])
    func seeThroughPictureGetsABackingItsInkShowsUpOn(level: Double, type: UTType) async throws {
        let file = try PhotoFixture(image: PhotoFixture.lettering(level: level), type: type).data()
        let photo = try await importer.read(file)
        for image in [photo.original, photo.thumbnail] {
            let opened = try OpenedPhoto(image)
            let ink = try opened.color(across: 0.25, down: 0.5)
            let backing = try opened.color(across: 0.75, down: 0.5)
            #expect(abs(ink[0] - level) < 0.03)
            #expect(abs(backing[0] - (1 - level)) < 0.03)
            #expect(backing[3] == 1)
        }
    }

    /// Ink of a middling gray can be read on either, and paper is white.
    @Test func cutoutIsLaidOnWhiteUnlessItIsNearlyWhite() async throws {
        for (level, expected) in [(0.5, 1.0), (0.7, 1.0), (0.9, 0.0)] {
            let file = try PhotoFixture(
                image: PhotoFixture.lettering(level: level), type: .png
            ).data()
            let backing = try await OpenedPhoto(importer.read(file).thumbnail)
                .color(across: 0.75, down: 0.5)
            #expect(abs(backing[0] - expected) < 0.03, "\(level)")
        }
    }

    // MARK: The thumbnail

    @Test(arguments: [
        ((1200, 900), (683, 512)), ((900, 1200), (512, 683)), ((1200, 1200), (512, 512)),
        // A panorama is held to 1,024 pixels, whatever that leaves of its shorter side.
        ((3000, 1000), (1024, 341)),
        // Nothing is enlarged.
        ((600, 400), (600, 400)), ((120, 80), (120, 80)), ((1, 1), (1, 1)),
    ])
    func thumbnailIsAJPEGOf512PixelsOnTheShorterSide(
        size: (width: Int, height: Int), expected: (width: Int, height: Int)
    ) async throws {
        let file = try PhotoFixture(
            image: PhotoFixture.flat((0, 0, 0), width: size.width, height: size.height)
        ).data()
        let thumbnail = try await OpenedPhoto(importer.read(file).thumbnail)
        #expect(thumbnail.type == UTType.jpeg.identifier)
        // Systems differ in how they round.
        #expect(try abs(#require(thumbnail.width) - expected.width) <= 1)
        #expect(try abs(#require(thumbnail.height) - expected.height) <= 1)
        #expect(try #require(thumbnail.width) <= 1024)
    }

    @Test func previewInsideTheFileIsNotUsed() async throws {
        let file = try PhotoFixture(
            image: PhotoFixture.quarters(width: 1200, height: 900),
            properties: [kCGImageDestinationEmbedThumbnail: true]
        ).data()
        #expect(try await OpenedPhoto(importer.read(file).thumbnail).width == 683)
    }

    /// The thumbnail is stored in the synced record, and CloudKit takes no record over a
    /// megabyte.
    @Test func thumbnailOfNoiseTakesUnderHalfARecord() async throws {
        let file = try PhotoFixture(image: PhotoFixture.noise(width: 1024, height: 512)).data()
        let thumbnail = try await importer.read(file).thumbnail
        #expect(try OpenedPhoto(thumbnail).width == 1024)
        #expect(thumbnail.count < 500_000)
    }

    // MARK: Callers

    @Test func readsASliceOfALargerFile() async throws {
        let file = try PhotoFixture(image: PhotoFixture.quarters(width: 60, height: 40)).data()
        let slice = (Data(repeating: 0xFF, count: 100) + file).dropFirst(100)
        #expect(try await importer.read(slice) == importer.read(file))
    }

    /// Side by side in the simulator, fewer than these would keep each other waiting for good.
    /// So it is first tried with something harmless: a test that hangs says nothing. None of
    /// them may hold up the main thread either, where the reader types.
    @Test func manyImportsAtOnceAllComeToAnEnd() async throws {
        let workers = Mutex((now: 0, most: 0, onMainThread: 0))
        await withTaskGroup { group in
            for _ in 0..<40 {
                group.addTask {
                    await PhotoImporter().perform {
                        workers.withLock {
                            $0.now += 1
                            $0.most = max($0.most, $0.now)
                            if Thread.isMainThread { $0.onMainThread += 1 }
                        }
                        usleep(2000)
                        workers.withLock { $0.now -= 1 }
                    }
                }
            }
        }
        try #require(workers.withLock { $0.most } == 1)
        #expect(workers.withLock { $0.onMainThread } == 0)

        let file = try PhotoFixture(
            image: PhotoFixture.quarters(width: 1200, height: 900), type: .heic
        ).data()
        let expected = try await importer.read(file)
        let photos = try await withThrowingTaskGroup(of: ImportedPhoto.self) { group in
            for _ in 0..<40 {
                group.addTask { try await PhotoImporter().read(file) }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(photos == Array(repeating: expected, count: 40))
    }
}
