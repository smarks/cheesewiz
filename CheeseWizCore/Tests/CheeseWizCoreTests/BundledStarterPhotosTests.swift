import Foundation
import ImageIO
import Testing

@testable import CheeseWizCore

/// The starter photos that ship with the app, held to what their list says of them.
struct BundledStarterPhotosTests {
    private let content: StarterContent

    init() throws {
        content = try StarterContent(set: .bundled(), photos: .bundled(thumbnail: { $0 }))
    }

    private var entries: [StarterPhoto] { content.photos.entries }

    private func imageSource(of entry: StarterPhoto) throws -> CGImageSource {
        let data = try content.photos.image(entry.file)
        return try #require(CGImageSourceCreateWithData(data as CFData, nil), "\(entry.file)")
    }

    /// Making the content already refuses a photo of a cheese the set does not have.
    @Test func theCheesesWithoutAPhotoAreTheTwoNoneWasFoundFor() {
        let without = content.set.cheeses.filter { content.photos(of: $0).isEmpty }
        #expect(without.map(\.key.text).sorted() == ["cheese.havarti", "cheese.queso-fresco"])
    }

    /// 1,600 pixels is as long as the app ships a photo. A resized photo's length is part
    /// of what its credit says was changed.
    @Test func everyListedImageCanBeReadAndHasTheSizeItsListSays() throws {
        for entry in entries {
            let source = try imageSource(of: entry)
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil), "\(entry.file)")
            let length = max(image.width, image.height)
            #expect(length <= 1_600, "\(entry.file)")
            guard entry.changes.contains("Resized") else { continue }
            let stated = entry.changes.firstMatch(of: /Resized to ([0-9,]+) pixels/)
            #expect(stated?.1.replacing(",", with: "") == "\(length)", "\(entry.file)")
        }
    }

    /// ImageIO reads a JPEG that was cut short without complaint, so its last two bytes,
    /// the mark that ends every JPEG, are looked at too.
    @Test func everyListedImageIsWhole() throws {
        for entry in entries {
            let ending = try content.photos.image(entry.file).suffix(2)
            #expect(Array(ending) == [0xFF, 0xD9], "\(entry.file)")
        }
    }

    /// An image that no entry names would ship without its credit. Everything under
    /// Resources goes into the package, and all of it but the JSON files is photos.
    @Test func everyFileBesideTheListsIsAListedPhoto() throws {
        let resources = URL(filePath: #filePath)
            .deletingLastPathComponent()  // CheeseWizCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // CheeseWizCore
            .appending(path: "Sources/CheeseWizCore/Resources")
        let everything = try #require(FileManager.default.enumerator(
            at: resources, includingPropertiesForKeys: nil, options: .skipsHiddenFiles))
        let photos = everything.compactMap { $0 as? URL }
            .filter { !$0.hasDirectoryPath && $0.pathExtension != "json" }
        #expect(photos.map(\.lastPathComponent).sorted() == entries.map(\.file).sorted())
    }

    /// Where a photo was taken is nothing the app needs to publish. ImageIO gives
    /// coordinates under GPS, and the places named in IPTC or XMP under IPTC.
    @Test func noImageSaysWhereItWasTaken() throws {
        for entry in entries {
            let copied = CGImageSourceCopyPropertiesAtIndex(try imageSource(of: entry), 0, nil)
            let properties = try #require(copied as? [CFString: Any], "\(entry.file)")
            #expect(properties[kCGImagePropertyGPSDictionary] == nil, "\(entry.file)")
            #expect(properties[kCGImagePropertyIPTCDictionary] == nil, "\(entry.file)")
        }
    }

    /// What the licenses ask for besides their own name and link: who made the photo,
    /// where it came from, and what was changed.
    @Test func everyPhotoStatesItsCredit() {
        for entry in entries {
            for text in [entry.caption, entry.author, entry.changes] {
                #expect(TypedName(showing: text)?.text == text, "\(entry.key.text)")
            }
            let source = entry.sourceURL
            #expect(source.scheme == "https" && source.host() != nil, "\(entry.key.text)")
        }
    }

    /// The licenses a photo may have, by the page that states each. Those that forbid
    /// selling or changing do not fit an app that is sold and shows pictures cropped, and
    /// those that ask for sharing alike were left out on purpose.
    private let allowedLicenses = [
        "https://creativecommons.org/publicdomain/zero/1.0/deed.en": "CC0",
        "https://commons.wikimedia.org/wiki/Template:PD-PDphoto.org": "Public domain",
        "https://commons.wikimedia.org/wiki/Template:PD-self": "Public domain",
        "https://creativecommons.org/licenses/by/2.0/": "CC BY 2.0",
        "https://creativecommons.org/licenses/by/2.0/de/deed.en": "CC BY 2.0 de",
        "https://creativecommons.org/licenses/by/2.5/": "CC BY 2.5",
        "https://creativecommons.org/licenses/by/3.0/": "CC BY 3.0",
        "https://creativecommons.org/licenses/by/4.0/": "CC BY 4.0",
    ]

    @Test func everyLicenseIsAllowedAndIsTheOneItsLinkStates() {
        for entry in entries {
            let stated = allowedLicenses[entry.licenseLink.absoluteString]
            #expect(stated == entry.license, "\(entry.key.text): \(entry.licenseLink)")
        }
    }
}
