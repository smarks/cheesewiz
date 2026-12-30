import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// How much of the disk the book takes, for Settings → iCloud.
struct BookFilesTests {
    /// A photo's original is a file of its own beside the store, in a hidden folder, and is
    /// most of a book with photos.
    @Test func theSizeCountsTheStoreAndTheOriginalsBesideIt() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "CheeseWizCoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            #expect(throws: Never.self) { try FileManager.default.removeItem(at: folder) }
        }
        let store = folder.appending(path: "Book.store")
        let container = try BookContainer.make(at: .onDisk(store), sync: .off)
        let context = ModelContext(container)
        let book = Book(context: context)
        book.addCheese(named: "Comté")
        try book.save()
        let files = try #require(book.files)
        let before = try await files.byteCount()
        #expect(before > 0)

        let sizeOfOriginal = 5_000_000
        context.insert(PhotoOriginal(imageData: Data(count: sizeOfOriginal)))
        try book.save()
        let after = try await files.byteCount()
        #expect(after - before >= sizeOfOriginal)
        // Counted once: the store holds no second copy.
        #expect(after - before < sizeOfOriginal * 3 / 2)
    }

    @Test func aFolderThatCannotBeReadIsAnErrorAndNotASizeOfNothing() async {
        let nowhere = BookFiles(folder: URL(filePath: "/no such folder"))
        await #expect(throws: CocoaError.self) { try await nowhere.byteCount() }
    }

    @Test func aBookInMemoryHasNoFiles() throws {
        #expect(try TestBook().book.files == nil)
    }
}
