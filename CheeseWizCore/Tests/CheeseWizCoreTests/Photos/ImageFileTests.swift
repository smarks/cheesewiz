import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CheeseWizCore

/// Which files are let in.
extension PhotoTests {
    // MARK: Kinds

    @Test func whatIsNoPictureIsRefused() async throws {
        await #expect(throws: PhotoImportError.empty) { try await importer.read(Data()) }
        let words = Data("Comté, bought at the market on Saturday.".utf8)
        await #expect(throws: PhotoImportError.unsupportedKind) { try await importer.read(words) }
        let document = try PhotoFixture.pdf()
        await #expect(throws: PhotoImportError.unsupportedKind) {
            try await importer.read(document)
        }
    }

    /// ImageIO would show half of one of these as if it were a whole one.
    @Test func kindWhoseEndCannotBeToldIsRefused() async throws {
        let picture = try PhotoFixture.quarters(width: 60, height: 40)
        let bitmap = try PhotoFixture(image: picture, type: .bmp).data()
        await #expect(throws: PhotoImportError.unsupportedKind) { try await importer.read(bitmap) }
        let plain = Data("P6 60 40 255\n".utf8) + Data(repeating: 90, count: 60 * 40 * 3)
        await #expect(throws: PhotoImportError.unsupportedKind) { try await importer.read(plain) }
    }

    /// The app has words of its own for it.
    @Test func rawFileIsRefusedAsOne() async {
        await #expect(throws: PhotoImportError.raw) {
            try await importer.read(PhotoFixture.raw())
        }
    }

    /// ImageIO takes some RAW files for a TIFF, and shows the small preview they begin with. A
    /// picture that was taken out of a file with several can still have the flag of a preview.
    @Test func rawFileThatPassesForATIFFIsRefusedAsOne() async {
        // A smaller copy of another picture, and one that is not the main copy.
        for flags in [1, 0x10001] {
            for file in [
                PhotoFixture.tiff(flags: flags, others: [8]),
                PhotoFixture.listedTwice(tiff: PhotoFixture.tiff(flags: flags)),
            ] {
                await #expect(throws: PhotoImportError.raw) { try await importer.read(file) }
            }
        }
        let alone = PhotoFixture.tiff(flags: 1)
        await #expect(throws: Never.self) { try await importer.read(alone) }
        // One page of several, as a scanner writes them.
        let page = PhotoFixture.listedTwice(tiff: PhotoFixture.tiff(flags: 2))
        await #expect(throws: Never.self) { try await importer.read(page) }
    }

    /// There is nothing wrong with it, and ImageIO can show it.
    @Test func bigTIFFIsNotCalledDamaged() async throws {
        let file = PhotoFixture.bigTIFF()
        #expect(try OpenedPhoto(file).width == 160)
        await #expect(throws: PhotoImportError.unsupportedKind) { try await importer.read(file) }
    }

    // MARK: Files cut short

    private enum Whole: CaseIterable {
        case baselineJPEG, progressiveJPEG, png, heic, avif, webP, gif
        case tiff, tiffInTiles, tiffWithShortNumbers, tiffOfAMac, tiffWithPalette, tiffByImageIO

        func data() throws -> Data {
            let picture = try PhotoFixture.noise(width: 300, height: 200)
            return switch self {
            case .baselineJPEG: try PhotoTests.jpeg(isProgressive: false)
            case .progressiveJPEG: try PhotoTests.jpeg(isProgressive: true)
            case .png: try PhotoFixture(image: picture, type: .png).data()
            case .heic: try PhotoFixture(image: picture, type: .heic).data()
            case .avif: try PhotoFixture.avif()
            case .webP: PhotoFixture.webP(width: 300, height: 200)
            case .gif: try PhotoFixture(image: picture, type: .gif).data()
            case .tiff: PhotoFixture.tiff()
            case .tiffInTiles: PhotoFixture.tiff(layout: .tiles)
            case .tiffWithShortNumbers: PhotoFixture.tiff(layout: .stripsInShorts)
            case .tiffOfAMac: PhotoFixture.tiff(order: .big)
            case .tiffWithPalette: PhotoFixture.tiffWithPalette()
            case .tiffByImageIO: try PhotoFixture(image: picture, type: .tiff).data()
            }
        }
    }

    @Test(arguments: Whole.allCases)
    private func fileCutShortIsDamaged(kind: Whole) async throws {
        let whole = try kind.data()
        await #expect(throws: Never.self) { try await importer.read(whole) }
        // The last byte of a GIF only says that it is the last.
        for length in [whole.count * 8 / 10, whole.count * 9 / 10, whole.count - 2] {
            await #expect(throws: PhotoImportError.damaged, "\(length) of \(whole.count) bytes") {
                try await importer.read(whole.prefix(length))
            }
        }
    }

    /// ImageIO writes a TIFF with the picture first, then the directory, then what the
    /// directory points at, the color profile last. With any of it missing, the picture is
    /// still shown, in colors that are not its own.
    @Test func tiffNeedsAllThatFollowsItsPicture() throws {
        let whole = try Whole.tiffByImageIO.data()
        let directory = whole[4..<8].reduce(0) { $0 << 8 | Int($1) }
        #expect(whole.count - directory > 3000)
        #expect(ImageFileCompleteness.isWhole(whole, type: .tiff))
        let accepted = (directory..<whole.count).filter {
            ImageFileCompleteness.isWhole(whole.prefix($0), type: .tiff)
        }
        #expect(accepted.isEmpty)
    }

    /// What is missing of the directory could have named the colors. Here all that says where
    /// the picture is comes before the cut. ImageIO finds no picture in such a file either, so
    /// only asking the check itself shows that it works.
    @Test func tiffCutInsideItsDirectoryIsDamaged() async {
        let whole = PhotoFixture.tiffEndingInItsDirectory()
        await #expect(throws: Never.self) { try await importer.read(whole) }
        let cut = whole.dropLast(10)
        #expect(!ImageFileCompleteness.isWhole(cut, type: .tiff))
        await #expect(throws: PhotoImportError.damaged) { try await importer.read(cut) }
    }

    // MARK: Files damaged inside

    /// When it cannot decode a HEIC or an AVIF, ImageIO can return a picture of the right size
    /// that has no pixels. Drawn, it would be stored as a blank white photo. For that a single
    /// wrong byte is enough on a Mac. In the iOS simulator the start of the picture has to be
    /// missing; with a wrong byte the photo comes in there, and shows the damage.
    @Test func damagedPictureIsNeverStoredBlank() async throws {
        let heic = try PhotoFixture(
            image: PhotoFixture.noise(width: 300, height: 200), type: .heic
        ).data()
        var images: [Data] = []
        for whole in [heic, try PhotoFixture.avif()] {
            let start = try #require(
                whole.range(of: Data("mdat".utf8), options: .backwards)
            ).upperBound
            let middle = (start + whole.count) / 2
            for file in [
                whole.prefix(middle) + [whole[middle] ^ 0xFF] + whole.dropFirst(middle + 1),
                whole.prefix(start) + Data(count: 100) + whole.dropFirst(start + 100),
            ] {
                do throws(PhotoImportError) {
                    images.append(try await importer.read(file).original)
                } catch {
                    #expect(error == .damaged)
                }
                do throws(PhotoImportError) {
                    images.append(
                        try PhotoRendering.thumbnail(of: file, longestSide: 60, quality: 0.7)
                    )
                } catch {
                    #expect(error == .conversionFailed)
                }
            }
        }
        for image in images {
            let opened = try OpenedPhoto(image)
            let isBlank = try [0.2, 0.4, 0.6, 0.8].allSatisfy {
                try opened.color(across: $0, down: $0).allSatisfy { $0 > 0.98 }
            }
            #expect(!isBlank)
        }
    }

    // MARK: JPEG

    private static func jpeg(isProgressive: Bool, hasPreview: Bool = false) throws -> Data {
        try PhotoFixture(
            image: PhotoFixture.noise(width: 300, height: 200),
            properties: [
                kCGImagePropertyJFIFDictionary: [kCGImagePropertyJFIFIsProgressive: isProgressive],
                kCGImageDestinationEmbedThumbnail: hasPreview,
            ]
        ).data()
    }

    @Test func endOfAPreviewIsNotThatOfThePicture() async throws {
        let whole = try Self.jpeg(isProgressive: false, hasPreview: true)
        for share in [0.3, 0.6, 0.9] {
            let length = Int(Double(whole.count) * share)
            await #expect(throws: PhotoImportError.damaged) {
                try await importer.read(whole.prefix(length))
            }
        }
    }

    @Test func whatFollowsAJPEGDoesNotMatter() async throws {
        let whole = try Self.jpeg(isProgressive: false)
        let expected = try await importer.read(whole)
        for trailer in [Data("SEFT trailer".utf8), Data(count: 5000), whole.prefix(3000)] {
            #expect(try await importer.read(whole + trailer) == expected)
        }
    }

    /// The length counts its own two bytes.
    @Test func segmentShorterThanItsOwnLengthIsDamage() async throws {
        let whole = try Self.jpeg(isProgressive: false)
        func file(withLength length: UInt8) -> Data {
            whole.prefix(2) + Data([0xFF, 0xE5, 0, length]) + whole.dropFirst(2)
        }
        let harmless = file(withLength: 2)
        await #expect(throws: Never.self) { try await importer.read(harmless) }
        for length: UInt8 in [0, 1] {
            let file = file(withLength: length)
            await #expect(throws: PhotoImportError.damaged) { try await importer.read(file) }
            // Not left to ImageIO, which is what refuses it first.
            #expect(!ImageFileCompleteness.isWhole(file, type: .jpeg))
        }
    }

    /// What looks like the end marker is inside the segment then.
    @Test func segmentThatRunsPastTheEndIsDamage() async throws {
        let whole = try Self.jpeg(isProgressive: false)
        let file = whole.dropLast(2) + Data([0xFF, 0xE5, 0xFF, 0xFF]) + whole.suffix(2)
        await #expect(throws: PhotoImportError.damaged) { try await importer.read(file) }
    }

    // MARK: HEIC

    @Test func looseBytesAfterAHEICDoNoHarm() async throws {
        let whole = try PhotoFixture(
            image: PhotoFixture.noise(width: 300, height: 200), type: .heic
        ).data()
        let expected = try await importer.read(whole)
        let extras = [
            Data([0]), Data(count: 7), Data(count: 16), Data("SEFT trailer".utf8),
            // A box whose length is written in 64 bits.
            PhotoFixture.box("free", RawFields(.big).integer(24, 8) + Data(count: 8), declaring: 1),
        ]
        for extra in extras {
            #expect(try await importer.read(whole + extra) == expected)
        }
    }

    @Test func heicWhoseLastBoxHasNoLengthReachesToTheEnd() async throws {
        let whole = try PhotoFixture(
            image: PhotoFixture.noise(width: 300, height: 200), type: .heic
        ).data()
        let name = try #require(whole.range(of: Data("mdat".utf8), options: .backwards))
        let file = whole.prefix(name.lowerBound - 4) + Data(count: 4) + whole[name.lowerBound...]
        await #expect(throws: Never.self) { try await importer.read(file) }
    }

    @Test func pictureDataThatRunsPastTheEndOfAHEICIsNoticed() async throws {
        let whole = try PhotoFixture(
            image: PhotoFixture.noise(width: 300, height: 200), type: .heic
        ).data()
        let long = PhotoFixture.box(
            "free", RawFields(.big).integer(24, 8) + Data(count: 8), declaring: 1
        )
        let unfinished = PhotoFixture.box("mdat", Data(count: 20), declaring: 4000)
        for file in [whole + unfinished, whole + long + unfinished] {
            await #expect(throws: PhotoImportError.damaged) { try await importer.read(file) }
        }
    }

    // MARK: Size

    /// Opens a file and checks it, which decodes nothing.
    private func open(
        _ file: Data, largestPeakByteCount: Int = PhotoImporter.Settings().largestPeakByteCount
    ) throws(PhotoImportError) -> ImageFile {
        try ImageFile(file, longestSide: 4096, largestPeakByteCount: largestPeakByteCount)
    }

    @Test func hugeDeclaredSizeIsRefusedBeforeAnythingIsDecoded() throws {
        let file = PhotoFixture.webP(width: 8000, height: 8000) + Data(count: 5_000_000)
        #expect(throws: PhotoImportError.tooLarge) { try open(file) }
        // At an eighth of its size, the least that a JPEG is read at, the first still takes a
        // little over the limit. Stored with fewer pixels it would come in under the limit, but
        // a picture is stored smaller only where that halves it in reading.
        for side in [57_000, 65_500] {
            let jpeg = try PhotoFixture.jpeg(
                declaringWidth: side, height: side, padding: 25_000_000
            )
            #expect(throws: PhotoImportError.tooLarge) { try open(jpeg) }
        }
        let tiny = try PhotoFixture.jpeg(declaringWidth: 65_000, height: 65_000, padding: 0)
        #expect(throws: PhotoImportError.damaged) { try open(tiny) }
    }

    /// The most that phones have, the sizes on either side of where halving begins, and about
    /// the largest square that comes in, which is read at an eighth of its size.
    @Test(arguments: [
        (8160, 6120, 4096), (12_000, 9000, 4096), (16_320, 12_288, 4096), (8000, 7000, 3999),
        (8192, 8192, 4095), (8194, 8194, 4096), (56_500, 56_500, 4096),
    ])
    func jpegIsHalvedUntilThereIsMemoryForIt(width: Int, height: Int, side: Int) throws {
        let file = try PhotoFixture.jpeg(
            declaringWidth: width, height: height, padding: 25_000_000
        )
        #expect(try open(file).decodedSide == side)
    }

    /// To be stored with sides of 20 pixels, these 400 are divided by 16 in reading, but in a
    /// JPEG only by 8. That takes the memory given here and one byte more.
    @Test func onlyAJPEGIsReadAtNoLessThanAnEighthOfItsSize() throws {
        func opened(_ type: UTType) throws -> ImageFile {
            let picture = try PhotoFixture.quarters(width: 400, height: 400)
            return try ImageFile(
                PhotoFixture(image: picture, type: type).data(), longestSide: 20,
                largestPeakByteCount: 22_399
            )
        }
        #expect(throws: PhotoImportError.tooLarge) { try opened(.jpeg) }
        for type in [UTType.heic, .png, .tiff] {
            #expect(try opened(type).decodedSide == 20)
        }
    }

    /// Whatever memory it may take. Nothing here may decode these files: from a false height
    /// of 32,832 on, Apple's scaler never returns, and the process cannot be ended.
    @Test func heifWithASideOver20000PixelsIsRefused() throws {
        let heic = try PhotoFixture(image: PhotoFixture.flat((1, 0, 0)), type: .heic).data()
        for file in [heic, try PhotoFixture.avif()] {
            for (width, height) in [(20_001, 40), (40, 20_001)] {
                let tooLong = try PhotoFixture.heif(file, declaringWidth: width, height: height)
                #expect(throws: PhotoImportError.tooLarge) {
                    try open(tooLong, largestPeakByteCount: .max)
                }
            }
        }
        let longest = try open(
            PhotoFixture.heif(heic, declaringWidth: 20_000, height: 40), largestPeakByteCount: .max
        )
        #expect(longest.width == 20_000)
        // A panorama in another format can be longer.
        let panorama = try PhotoFixture.jpeg(declaringWidth: 30_000, height: 900, padding: 500_000)
        #expect(try open(panorama).width == 30_000)
    }

    /// A picture of these 160,000 pixels, reduced to a quarter of its sides, is halved once
    /// while it is read, and once more when there is not the memory for that. In some formats
    /// it cannot be, and takes far more.
    @Test func sizeLimitGoesByWhatAFormatTakesToDecode() async throws {
        func storedSide(_ file: Data, _ largestPeakByteCount: Int) async throws -> Int? {
            var settings = PhotoImporter.Settings()
            settings.longestOriginalSide = 100
            settings.largestPeakByteCount = largestPeakByteCount
            let photo: ImportedPhoto
            do throws(PhotoImportError) {
                photo = try await PhotoImporter(settings: settings).read(file)
            } catch {
                #expect(error == .tooLarge)
                return nil
            }
            return try OpenedPhoto(photo.original).width
        }
        func file(
            _ type: UTType, bitsPerComponent: Int = 8, isInterlaced: Bool = false
        ) throws -> Data {
            try PhotoFixture(
                image: PhotoFixture.quarters(
                    width: 400, height: 400, bitsPerComponent: bitsPerComponent
                ),
                type: type,
                properties: isInterlaced
                    ? [kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGInterlaceType: 1]] : [:]
            ).data()
        }
        // How much it takes halved once, and halved twice.
        let peaks = [
            (UTType.jpeg, 380_000, 138_806), (.heic, 360_000, 119_204), (.png, 360_000, 119_204),
            (.tiff, 360_000, 119_204),
        ]
        for (type, once, twice) in peaks {
            let file = try file(type)
            #expect(try await storedSide(file, once + 1) == 100)
            #expect(try await storedSide(file, once - 1) == 99)
            #expect(try await storedSide(file, twice + 1) == 99)
            #expect(try await storedSide(file, twice - 1) == nil)
        }
        for type in [UTType.png, .tiff] {
            let file = try file(type, bitsPerComponent: 16)
            #expect(try await storedSide(file, 600_001) == 100)
            #expect(try await storedSide(file, 599_999) == 99)
            #expect(try await storedSide(file, 237_611) == nil)
        }
        let decodedWhole = [
            try file(.gif), try file(.png, isInterlaced: true),
            PhotoFixture.webP(width: 400, height: 400),
        ]
        for file in decodedWhole {
            #expect(try await storedSide(file, 1_640_001) == 100)
            #expect(try await storedSide(file, 1_639_999) == nil)
        }
    }

    // MARK: Time

    /// Two files that would keep a reader busy for minutes if it followed each field, or
    /// each beginning of a picture, as far as it goes.
    @Test(.timeLimit(.minutes(1)))
    func checkingTakesNoLongerForARepetitiveFile() {
        let (little, fieldCount, valueCount) = (RawFields(), 20_000, 100_000)
        func field(_ tag: Int) -> Data {
            little.integer(tag, 2) + little.integer(4, 2) + little.integer(valueCount, 4)
                + little.integer(10 + fieldCount * 12, 4)
        }
        var directory = Data("II".utf8) + little.integer(42, 2) + little.integer(8, 4)
            + little.integer(fieldCount, 2)
        for tag in [273, 279] {
            directory += [Data](repeating: field(tag), count: fieldCount / 2).joined()
        }
        directory += Data(count: valueCount * 4)
        #expect(ImageFileCompleteness.isWhole(directory, type: .tiff))

        // Segments that hold nothing, and starts of pictures without a picture.
        let pieces = [Data([0xFF, 0xE5, 0, 2]), Data([0xFF, 0xD8, 0xFF])].map {
            Data([Data](repeating: $0, count: 200_000).joined())
        }
        let jpeg = Data([0xFF, 0xD8]) + pieces[0] + pieces[1]
        #expect(!ImageFileCompleteness.isWhole(jpeg, type: .jpeg))
    }
}
