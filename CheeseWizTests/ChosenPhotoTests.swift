import CheeseWizCore
import Foundation
import ImageIO
import SwiftUI
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import CheeseWiz

/// How the file of a chosen photo is come by.
@MainActor
struct ChosenPhotoTests {
    // MARK: Files

    /// Without this leave the Mac and iOS refuse a file from outside the app's own folders. A
    /// test has no such file, and so watches it being asked for and given back.
    @Test func aFileIsReadWithLeaveWhichIsThenGivenBack() async throws {
        let address = try #require(FixturePhotos.files().first)
        let log = Mutex<[String]>([])
        let scope = SecurityScope {
            log.append("enter \($0.lastPathComponent)")
            return true
        } leave: {
            log.append("leave \($0.lastPathComponent)")
        }
        let file = try await ChosenPhoto(address, scope: scope).file()
        #expect(file.name == "Wedge.jpg")
        #expect(try file.data == Data(contentsOf: address))
        #expect(log.withLock(\.self) == ["enter Wedge.jpg", "leave Wedge.jpg"])

        // Leave that was not given is not given back, or the count the system keeps is wrong.
        log.withLock { $0 = [] }
        let refused = SecurityScope { _ in false } leave: { _ in log.append("leave") }
        _ = try await ChosenPhoto(address, scope: refused).file()
        #expect(log.withLock(\.self) == [])
    }

    /// A file can have hundreds of megabytes, and be no picture at all.
    @Test func aFileStaysOnTheDiskUntilItIsLookedAt() async throws {
        let address = try #require(FixturePhotos.files().first)
        let whole = try Data(contentsOf: address)
        let chosen = try await ChosenPhoto(address).file()
        #expect(isOnDisk(chosen.data))
        #expect(!isOnDisk(whole))

        // From the Photos app, whose file is deleted as soon as it has been handed over.
        let provider = try provider(of: address)
        let picked = try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadTransferable(type: PickedPhoto.self) { continuation.resume(with: $0) }
        }
        #expect(isOnDisk(picked.file.data))
        #expect(picked.file.data == whole)
        #expect(picked.file.name.hasPrefix("Wedge"))
    }

    @Test func whatIsReadOfAFileStaysWhenTheFileIsDeleted() async throws {
        let address = try #require(FixturePhotos.files().first)
        let whole = try Data(contentsOf: address)
        let chosen = try await ChosenPhoto(address).file()
        try FileManager.default.removeItem(at: address)
        #expect(chosen.data == whole)
    }

    /// Whether the bytes are those of a file the system reads when they are asked for.
    private func isOnDisk(_ data: Data) -> Bool {
        data.withUnsafeBytes { bytes in
            var address = vm_address_t(bitPattern: bytes.baseAddress)
            var size = vm_size_t()
            var region = vm_region_extended_info()
            var count = mach_msg_type_number_t(
                MemoryLayout<vm_region_extended_info>.size / MemoryLayout<natural_t>.size
            )
            var object = mach_port_t()
            let result = withUnsafeMutablePointer(to: &region) { region in
                region.withMemoryRebound(to: Int32.self, capacity: Int(count)) {
                    vm_region_64(
                        mach_task_self_, &address, &size, VM_REGION_EXTENDED_INFO, $0, &count,
                        &object
                    )
                }
            }
            return result == KERN_SUCCESS && region.external_pager != 0
        }
    }

    // MARK: What other apps and devices hand over

    @Test func aPictureHandedOverIsReadUnderItsNameAsOftenAsItIsAskedFor() async throws {
        let address = try #require(FixturePhotos.files().first)
        let whole = try Data(contentsOf: address)
        let photo = ChosenPhoto(handedOver: try provider(of: address))
        for _ in 1...2 {
            let file = try await photo.file()
            #expect(file.data == whole)
            #expect(isOnDisk(file.data))
        }
        #expect(photo.name?.hasPrefix("Wedge") == true)
    }

    private func provider(of address: URL) throws -> NSItemProvider {
        let provider = try #require(NSItemProvider(contentsOf: address))
        provider.suggestedName = address.lastPathComponent
        return provider
    }

    @Test func whatIsNoPictureIsToldAsSuch() async throws {
        let provider = NSItemProvider(object: "Rind" as NSString)
        await #expect(throws: PhotoImportError.unsupportedKind) {
            try await ChosenPhoto(handedOver: provider).file()
        }
    }

    @Test func aPictureThatDoesNotArriveIsToldAsSuch() async throws {
        struct Gone: Error {}
        let provider = NSItemProvider()
        provider.registerFileRepresentation(for: .jpeg) { done in
            done(nil, false, Gone())
            return nil
        }
        let error = await #expect(throws: ChosenPhotoError.self) {
            try await ChosenPhoto(handedOver: provider).file()
        }
        #expect(
            error.map { String(localized: $0.reason) }?.hasPrefix("It did not arrive") == true)
    }

    // MARK: The camera

    #if os(iOS)
        /// The camera gives the picture as its chip lies, and says how the device was held.
        @Test(arguments: [
            (UIImage.Orientation.up, 1), (.down, 3), (.left, 8), (.right, 6), (.upMirrored, 2),
            (.downMirrored, 4), (.leftMirrored, 5), (.rightMirrored, 7),
        ])
        func aPictureTakenKeepsTheWayItWasHeld(held: UIImage.Orientation, inFile: Int) async throws {
            let picture = try #require(FixturePhotos.taken().cgImage)
            let photo = ChosenPhoto(
                taken: UIImage(cgImage: picture, scale: 1, orientation: held), details: [:]
            )
            let file = try await photo.file()
            let source = try #require(CGImageSourceCreateWithData(file.data as CFData, nil))
            let details = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            #expect(details?[kCGImagePropertyOrientation] as? Int == inFile)
        }

        /// In the book it is upright, and dated though the camera said nothing.
        @Test func aPictureTakenIsReadUprightWithItsDate() async throws {
            let picture = try #require(FixturePhotos.taken().cgImage)
            let moment = Date(timeIntervalSinceReferenceDate: 800_000_000)
            let photo = ChosenPhoto(
                taken: UIImage(cgImage: picture, scale: 1, orientation: .right), details: [:],
                at: moment
            )
            #expect(photo.isOnlyCopy)
            // The file says in which zone its clock was, so this one does not matter.
            let elsewhere = try #require(TimeZone(secondsFromGMT: -43_200))
            let imported = try await PhotoImporter().read(photo.file().data, timeZone: elsewhere)
            #expect(imported.takenOn == moment)
            #expect(imported.latitude == nil)
            let thumbnail = try #require(UIImage(data: imported.thumbnail))
            #expect(thumbnail.size.height > thumbnail.size.width)
        }

        @Test func whatTheCameraSaysOfAPictureIsBelieved() async throws {
            let picture = try FixturePhotos.taken()
            let exif: [CFString: Any] = [
                kCGImagePropertyExifDateTimeOriginal: "2024:05:03 12:00:00",
                kCGImagePropertyExifOffsetTimeOriginal: "+02:00",
            ]
            let photo = ChosenPhoto(
                taken: picture, details: [kCGImagePropertyExifDictionary: exif]
            )
            let imported = try await PhotoImporter().read(photo.file().data, timeZone: .gmt)
            #expect(imported.takenOn == (try Date("2024-05-03T10:00:00Z", strategy: .iso8601)))
        }

        @Test func theCameraIsNotBelievedAboutThePlaceOrASecondOrientation() async throws {
            let picture = try #require(FixturePhotos.taken().cgImage)
            let photo = ChosenPhoto(
                taken: UIImage(cgImage: picture, scale: 1, orientation: .up),
                details: [
                    kCGImagePropertyTIFFDictionary: [
                        kCGImagePropertyTIFFOrientation: 6, kCGImagePropertyTIFFModel: "Made up",
                    ],
                    kCGImagePropertyGPSDictionary: [
                        kCGImagePropertyGPSLatitude: 46.7, kCGImagePropertyGPSLatitudeRef: "N",
                        kCGImagePropertyGPSLongitude: 5.9, kCGImagePropertyGPSLongitudeRef: "E",
                    ],
                ]
            )
            let file = try await photo.file()
            let source = try #require(CGImageSourceCreateWithData(file.data as CFData, nil))
            let details = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            #expect(details?[kCGImagePropertyOrientation] as? Int == 1)
            #expect(details?[kCGImagePropertyGPSDictionary] == nil)
            // The rest stays.
            let tiff = details?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            #expect(tiff?[kCGImagePropertyTIFFModel] as? String == "Made up")

            let imported = try await PhotoImporter().read(file.data, timeZone: .gmt)
            #expect(imported.latitude == nil)
            #expect(imported.longitude == nil)
            let thumbnail = try #require(UIImage(data: imported.thumbnail))
            #expect(thumbnail.size.width > thumbnail.size.height)
        }
    #endif
}

extension Mutex where Value == [String] {
    fileprivate borrowing func append(_ line: String) {
        withLock { $0.append(line) }
    }
}
