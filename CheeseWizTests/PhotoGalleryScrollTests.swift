import CheeseWizCore
import Foundation
import SwiftUI
import Testing

@testable import CheeseWiz

/// A gallery as long as a keen photographer's, scrolled from its top to its end.
@MainActor
struct PhotoGalleryScrollTests {
    /// All two hundred thumbnails decoded take five times what the cache may keep, and their
    /// originals far more.
    @Test func memoryStaysFlatWhileTwoHundredPhotosScrollBy() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        let file = try Data(contentsOf: #require(FixturePhotos.files().first))
        let imported = try await PhotoImporter().read(file, timeZone: .current)
        test.book.change { book in
            for number in 1...200 {
                let date = Date(timeIntervalSinceReferenceDate: Double(number))
                try book.addPhoto(imported, to: .cheese(brie), at: date)
            }
        }
        let photos = PhotoOrder.dateTaken.sorted(test.book.snapshot.gallery(of: brie))
        #expect(photos.count == 200)

        let before = try footprint()
        let hosted = try HostedView(
            NavigationStack { CheesePhotosScreen(book: test.book, cheese: brie) },
            size: CGSize(width: 402, height: 874)
        )
        defer { hosted.close() }
        let scroller = try #require(
            hosted.views(PlatformScrollView.self).first { $0.heights.content > 5_000 }
        )
        var decoded: Set<UUID> = []
        var images: [UUID: WeakImage] = [:]
        while decoded.count < photos.count {
            let (content, shown, offset) = scroller.heights
            // Those above what shows have all been in sight.
            let passed = photos.prefix(Int(max(0, offset) / content * CGFloat(photos.count)))
            let isAtEnd = offset + shown >= content - 1
            try await hosted.wait(until: "every photo scrolled to is drawn") {
                // To ask the cache for one counts as showing it, so each is asked for once.
                for photo in photos where !decoded.contains(photo.recordIdentifier) {
                    if case .image(let image) = ThumbnailCache.shared[photo.recordIdentifier] {
                        decoded.insert(photo.recordIdentifier)
                        images[photo.recordIdentifier] = WeakImage(image: image)
                    }
                }
                return (isAtEnd ? photos : Array(passed))
                    .allSatisfy { decoded.contains($0.recordIdentifier) }
            }
            scroller.scroll(toOffset: min(offset + shown / 2, content - shown))
            hosted.layOut()
        }
        let held = photos.map { ThumbnailCache.shared[$0.recordIdentifier] != nil }
        #expect(!held.suffix(12).contains(false), "one of those in sight is not held")
        #expect(held.count { $0 } < 60)
        // SwiftUI itself was seen to hold on to one screenful, and on iOS 26 to some 60 to 75
        // of the 200, the last ones shown.
        let limit = if #available(iOS 27, macOS 27, *) { 40 } else { 100 }
        var kept = 0
        try await hosted.wait(until: "most views keep none the cache has let go, not \(kept)") {
            kept = zip(photos, held).count { !$1 && images[$0.recordIdentifier]?.image != nil }
            return kept < limit
        }
        // Other tests run beside this one and take memory of their own, which they give back.
        // What the gallery held on to would still be there.
        let sizes = images.values.compactMap(\.image).map { $0.bytesPerRow * $0.height }
        let keptBySwiftUI = kept * (sizes.max() ?? 0)
        try await hosted.wait(until: "no more is held than cache and views keep, and a margin") {
            (try? footprint()).map { $0 - before < 120_000_000 + keptBySwiftUI } ?? false
        }
    }

    private struct WeakImage {
        weak var image: CGImage?
    }

    /// What the system holds this process to account for.
    private func footprint() throws -> Int {
        var usage = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &usage) { usage in
            usage.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { integers in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), integers, &count)
            }
        }
        try #require(result == KERN_SUCCESS)
        return Int(usage.phys_footprint)
    }
}
