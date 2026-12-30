import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CheeseWizCore

/// What a photo that came with the app tells of its maker once it has left the app.
struct PhotoLicenseTests {
    private static let bundled: [StarterPhoto] =
        (try? StarterPhotos.bundled().entries) ?? []

    private func license(of entry: StarterPhoto) -> PhotoLicense {
        PhotoLicense(
            author: entry.author, name: entry.license, address: entry.licenseLink,
            source: entry.sourceURL, changes: entry.changes
        )
    }

    private func source(_ data: Data) throws -> CGImageSource {
        try #require(CGImageSourceCreateWithData(data as CFData, nil))
    }

    /// The encoded picture of a JPEG: all from the tables it is decoded with to its end. The
    /// segments before them, with what the file says of itself, are passed over.
    private func encodedPicture(_ jpeg: Data) throws -> Data {
        var rest = jpeg.dropFirst(2)
        while let marker = rest.dropFirst().first, (0xE0...0xEF).contains(marker) || marker == 0xFE {
            let length = rest.dropFirst(2).prefix(2).reduce(0) { $0 << 8 + Int($1) }
            rest = rest.dropFirst(2 + length)
        }
        try #require(rest.count > 1_000)
        return Data(rest)
    }

    @Test func everyBundledPhotoCanTellItsLicenseAndKeepsItsPicture() throws {
        #expect(Self.bundled.count == 49)
        for entry in Self.bundled {
            let original = try BundledFile.data(named: entry.file)
            let written = try license(of: entry).written(into: source(original))
            #expect(try encodedPicture(written) == encodedPicture(original), "\(entry.file)")

            let file = try source(written)
            let metadata = try #require(CGImageSourceCopyMetadataAtIndex(file, 0, nil))
            func text(_ path: String) -> String? {
                CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String?
            }
            let creditLine = "\(entry.author), \(entry.license)"
            #expect(text("dc:creator[0]") == entry.author)
            #expect(text("dc:rights[x-default]") == creditLine)
            #expect(text("photoshop:Credit") == creditLine)
            #expect(text("photoshop:Source") == entry.sourceURL.absoluteString)
            #expect(text("photoshop:Instructions") == entry.changes)
            #expect(text("xmpRights:UsageTerms") == entry.license)
            #expect(text("xmpRights:WebStatement") == entry.licenseLink.absoluteString)

            // As a program finds them that knows the older fields only.
            let properties = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any]
            let known = properties?[kCGImagePropertyIPTCDictionary] as? [CFString: Any]
            #expect(known?[kCGImagePropertyIPTCByline] as? [String] == [entry.author])
            #expect(known?[kCGImagePropertyIPTCCopyrightNotice] as? String == creditLine)
        }
    }

    /// None is made today for a file that is not a JPEG. This is what `written` says of them.
    @Test(arguments: [UTType.heic, .png, .tiff])
    func theOtherKindsKeepTheirPictureToo(type: UTType) throws {
        func pixels(_ data: Data) throws -> Data {
            let picture = CGImageSourceCreateImageAtIndex(try source(data), 0, nil)
            return try #require(picture?.dataProvider?.data) as Data
        }
        let original = try PhotoFixture(
            image: PhotoFixture.quarters(width: 600, height: 400), type: type, properties: [:]
        ).data()
        let written = try license(of: #require(Self.bundled.first)).written(into: source(original))
        #expect(written != original)
        #expect(try pixels(written) == pixels(original))
    }

    @Test func aPhotoOfTheReadersOwnHasNoLicense() throws {
        let testBook = try TestBook()
        let photo = testBook.insert(Photo())
        photo.credit = "Ansel"
        #expect(photo.licensed == nil)
        photo.license = "CC BY 4.0"
        #expect(photo.licensed?.author == "Ansel")
    }
}
