import Foundation
import Testing

@testable import CheeseWizCore

/// The credits the app shows, held to the list they come from. `BundledStarterPhotosTests`
/// holds the list to the photos and to the licenses.
struct PhotoCreditTests {
    @Test func everyStarterPhotoHasItsCredit() throws {
        let content = try StarterContent(set: .bundled(), photos: .bundled())
        let credits = try PhotoCredit.bundled()
        #expect(credits.count == content.photos.entries.count)
        for entry in content.photos.entries {
            let credit = try #require(credits.first { $0.id == entry.key.text })
            let cheese = content.set.cheeses.first { $0.key == entry.cheese }
            #expect(credit.cheese == cheese?.name)
            #expect(credit.caption == entry.caption)
            #expect(credit.author == entry.author)
            #expect(credit.license == entry.license)
            #expect(credit.licenseLink == entry.licenseLink)
            #expect(credit.source == entry.sourceURL)
            #expect(credit.changes == entry.changes)
        }
    }

    @Test func theCreditsComeByTheNameOfTheCheese() throws {
        let names = try PhotoCredit.bundled().map { NameFolding.fold($0.cheese) }
        #expect(names == names.sorted())
    }

    @Test func everyCreditHasItsPictureAtTheSizeAskedFor() throws {
        for credit in try PhotoCredit.bundled() {
            let picture = try credit.picture(longestSide: 120)
            #expect(max(picture.width, picture.height) == 120, "\(credit.id)")
        }
    }
}
