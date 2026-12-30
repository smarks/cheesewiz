import CheeseWizCore
import Foundation
import Testing

#if os(macOS)
    import AppKit
#endif

@testable import CheeseWiz

/// Handing the originals of photos on, and the words around it.
@MainActor
struct PhotoExportTests {
    private let test: TestOpenBook
    private let brie: Cheese
    private let comte: Cheese
    /// Rind and Wedge, on Brie.
    private let photos: [Photo]
    private let gallery: PhotoExports.Gallery
    private var exports: PhotoExports { test.book.photoExports }

    init() throws {
        test = try TestOpenBook(cheeses: "Brie", "Comté")
        brie = try #require(test.book.snapshot.cheeses.first)
        comte = try #require(test.book.snapshot.cheeses.last)
        photos = try test.addPhotos(
            "Rind", "Wedge", to: .cheese(brie), picture: .made(width: 60, height: 40)
        )
        gallery = Self.gallery(of: brie)
    }

    private static func gallery(of cheese: Cheese) -> PhotoExports.Gallery {
        PhotoExports.Gallery(page: cheese.recordIdentifier, name: cheese.name, visit: UUID())
    }

    private func names(of share: PhotoExports.Share?) -> [String]? {
        share?.files.map(\.lastPathComponent)
    }

    // MARK: The share sheet

    @Test func theOriginalsAreSharedUnderTheirCaptions() async throws {
        let exporting = exports.share(photos, from: gallery)
        #expect(exports.underWay.map(\.count) == [2])
        #expect(exports.isUnderWay(from: gallery))
        #expect(!exports.isUnderWay(from: Self.gallery(of: comte)))
        #expect(exports.shares.isEmpty)
        await exporting.value
        #expect(!exports.isUnderWay(from: gallery))
        #expect(exports.notices.isEmpty)
        let share = try #require(exports.share(askedForIn: gallery))
        #expect(names(of: share) == ["Rind.heic", "Wedge.heic"])
        for (file, photo) in zip(share.files, photos) {
            #expect(try Data(contentsOf: file) == photo.original?.imageData)
        }
        #expect(share.credits == nil)
        #expect(share.items.count == 2)

        // A gallery opened later is not the one that asked, and has it in a row.
        #expect(exports.share(askedForIn: Self.gallery(of: brie)) == nil)
        #expect(exports.shares.count == 1)
        exports.dismiss(share)
        #expect(exports.shares.isEmpty)
    }

    @Test func aPhotoThatIsGoneIsToldAndTheOthersAreShared() async throws {
        let exporting = exports.share(photos, from: gallery)
        test.book.change { try $0.delete(photos[0]) }
        await exporting.value
        #expect(names(of: exports.shares.first) == ["Wedge.heic"])
        #expect(exports.notices.map(\.message) == ["1 photo of Brie was not exported."])
        #expect(exports.notices.map(\.reason) == ["The full-size picture is not on this device."])
        // It stays while another export begins, and until it is dismissed.
        await exports.share([photos[1]], from: gallery).value
        #expect(exports.notices.count == 1)
        exports.dismiss(try #require(exports.notices.first))
        #expect(exports.notices.isEmpty)
    }

    // MARK: One after another

    /// The next waits, and neither gets the files of the other: all four photos have the same
    /// two names.
    @Test func anExportFromAnotherGalleryWaitsForTheOneUnderWay() async throws {
        let others = try test.addPhotos(
            "Rind", "Wedge", to: .cheese(comte), picture: .made(width: 90, height: 80)
        )
        let library = PhotosAppStandIn(isHeld: true)
        let adding = exports.add(photos, from: gallery, to: library.opened())
        let sharing = exports.share(others, from: Self.gallery(of: comte))
        #expect(exports.underWay.map(\.name) == ["Brie", "Comté"])
        for _ in 1...100 { await Task.yield() }
        #expect(exports.shares.isEmpty)
        await library.letGo()
        await adding.value
        #expect(await library.received == ["Wedge.heic": try #require(photos[1].original?.imageData)])
        await sharing.value
        let share = try #require(exports.shares.first)
        #expect(share.name == "Comté")
        for (file, photo) in zip(share.files, others) {
            #expect(try Data(contentsOf: file) == photo.original?.imageData)
        }
        #expect(exports.underWay.isEmpty)
    }

    /// The files of a share stay for the app they went to, until the next launch.
    @Test func filesDoNotStayOnceTheyAreNeededNoLonger() async throws {
        let folder = URL.temporaryDirectory.appending(path: "CheeseWizTests-\(UUID().uuidString)")
        defer { PhotoExports.remove(folder) }
        let exports = PhotoExports(of: test.book.photoOriginals, folder: folder)
        func left() throws -> Int {
            try FileManager.default.contentsOfDirectory(atPath: folder.path).count
        }
        for isAllowed in [true, false] {
            await exports.add(photos, from: gallery, to: PhotosAppStandIn().opened(to: isAllowed)).value
            #expect(try left() == 0)
        }
        await exports.share(photos, from: gallery).value
        await exports.share(photos, from: gallery).value
        for share in exports.shares {
            exports.dismiss(share)
            #expect(share.files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        }
        #expect(try left() == 2)
        PhotoExports.remove(folder)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    // MARK: The Photos app

    @Test func whatThePhotosAppTookAndWhatItDidNotAreBothTold() async throws {
        let library = PhotosAppStandIn()
        await exports.add(photos, from: gallery, to: library.opened()).value
        #expect(await library.received.keys.sorted() == ["Wedge.heic"])
        #expect(exports.shares.isEmpty)
        #expect(
            exports.notices.map(\.message) == [
                "1 photo of Brie was added to the Photos app.", "1 photo of Brie was not exported.",
            ]
        )
        #expect(exports.notices.last?.reason == CocoaError(.fileWriteOutOfSpace).localizedDescription)
    }

    @Test func nothingIsAddedWithoutLeaveAndTheWayToSettingsIsShown() async throws {
        let library = PhotosAppStandIn()
        await exports.add(photos, from: gallery, to: library.opened(to: false)).value
        #expect(await library.received.isEmpty)
        #expect(exports.notices.map(\.isForSettings) == [true])
        #expect(exports.underWay.isEmpty)
    }

    // MARK: Credits

    /// The text goes with a share. The file has the license in it wherever it goes.
    @Test func aPhotoWithALicenseTakesItsCreditAlong() async throws {
        let install = URL.temporaryDirectory.appending(path: "CheeseWizTests-\(UUID().uuidString)")
        defer { PhotoExports.remove(install) }
        let book = try OpenBook.atLaunch(
            arguments: [], applicationSupport: install,
            exportFolder: install.appending(path: "Exports"),
            defaults: TestOpenBook.emptyDefaults()
        )
        let starter = try #require(
            book.snapshot.cheeses.flatMap { book.snapshot.gallery(of: $0) }
                .first { $0.license == "CC BY 2.0" }
        )
        let license = try #require(starter.licensed)
        let cheese = try #require(starter.cheese)
        let own = try #require(
            book.change {
                try $0.addPhoto(.made(width: 60, height: 40), to: .cheese(cheese))
            }
        )
        await book.photoExports.share([starter, own], from: gallery).value
        let share = try #require(book.photoExports.shares.first)
        #expect(share.files.count == 2)
        #expect(share.items.count == 3)
        let changes = try #require(license.changes)
        let source = try #require(license.source)
        #expect(
            share.credits?.components(separatedBy: "\n") == [
                share.files[0].lastPathComponent, "Photo: \(license.author) · CC BY 2.0",
                "https://creativecommons.org/licenses/by/2.0/", changes,
                "Source: \(source.absoluteString)",
            ]
        )
        #expect(try Data(contentsOf: share.files[0]).contains(Data("CC BY 2.0".utf8)))
        #expect(starter.original?.imageData?.contains(Data("CC BY 2.0".utf8)) == false)
        #expect(try Data(contentsOf: share.files[1]) == own.original?.imageData)
    }

    #if os(macOS)
        /// Photos is not offered for files with a text beside them, and takes the files alone.
        @Test func thePhotosAppIsOfferedForPhotosWithCreditsToo() throws {
            let photosApp = try #require(NSSharingService(named: .addToIPhoto))
            let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).heic")
            try #require(photos[0].original?.imageData).write(to: file)
            defer { PhotoExports.remove(file) }
            func added(to items: [Any]) -> [String] {
                SharingPicker.servicesForFilesAlone(among: items).map(\.title)
            }
            #expect(added(to: [file, "Photo: fred_v"]).contains(photosApp.title))
            #expect(!added(to: [file]).contains(photosApp.title))
        }
    #endif

    // MARK: Names of files

    @Test func everyFileHasANameOfItsOwnThatADiskCanHold() {
        #expect(
            PhotoFileNames.names(for: ["Rind", "rind", "", "", "Brie/Meaux: cut\nopen", " .. "])
                == ["Rind", "rind 2", "Photo", "Photo 2", "Brie Meaux  cut open", "Photo 3"]
        )
        #expect(PhotoFileNames.names(for: ["Straße", "STRASSE"]) == ["Straße", "STRASSE 2"])
        let long = PhotoFileNames.names(for: [String(repeating: "é", count: 300)])
        #expect(long.map(\.utf8.count) == [200])
    }

    // MARK: Before photos are deleted

    @Test func theQuestionBeforeDeletingSaysHowManyAndWhatElseLosesThem() throws {
        #expect(PhotoDeletion([])?.title == nil)
        #expect(PhotoDeletion([photos[0]]).map { String(localized: $0.title) } == "Delete “Rind”?")
        let several = try #require(PhotoDeletion(photos))
        #expect(String(localized: several.title) == "Delete 2 photos?")
        #expect(String(localized: several.message) == "They are deleted at once, and cannot be brought back.")

        let tasting = try #require(test.book.change { try $0.addTasting(to: brie) })
        let entry = try #require(
            test.book.change { try $0.addJournalEntry(to: $0.addBatch(to: brie)) }
        )
        #expect(photos.map(\.origin) == [nil, nil])
        for owner in [PhotoOwner.tasting(tasting), .journalEntry(entry)] {
            let onLog = try test.addPhotos("", to: owner, picture: .made(width: 60, height: 40))
            #expect(onLog[0].origin != nil)
            #expect(
                PhotoDeletion([photos[1]] + onLog).map { String(localized: $0.message) }
                    == "Those on a tasting or a journal note go from there too. None can be brought back."
            )
        }
    }

    @Test func aCaptionOfSpacesIsNone() throws {
        let photo = try test.addPhotos(
            " \n ", to: .cheese(brie), picture: .made(width: 60, height: 40)
        )[0]
        #expect(photo.spokenName == "Photo with no caption")
        #expect(PhotoDeletion([photo]).map { String(localized: $0.title) } == "Delete this photo?")
    }
}
