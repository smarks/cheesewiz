import Foundation

/// The files that hold the book on this device: the store, its journal, and the full-size
/// photos beside it.
public struct BookFiles: Sendable {
    /// The app keeps the store in a folder of its own, so all that is in it is the book's.
    let folder: URL

    /// How much of the disk they take. It belongs to no actor, so the files are read off the
    /// main thread, whoever asks.
    public nonisolated func byteCount() async throws -> Int {
        let names = try FileManager.default.subpathsOfDirectory(
            atPath: folder.path(percentEncoded: false)
        )
        var total = 0
        for name in names {
            do {
                total += try folder.appending(path: name)
                    .resourceValues(forKeys: [.totalFileAllocatedSizeKey])
                    .totalFileAllocatedSize ?? 0
            } catch CocoaError.fileReadNoSuchFile {
                // Gone since the folder was listed, as the store's journal can be.
                continue
            }
        }
        return total
    }
}

extension Book {
    /// Nil for a book that is kept in memory only.
    public var files: BookFiles? {
        guard let store = context.container.configurations.first, !store.isStoredInMemoryOnly
        else { return nil }
        return BookFiles(folder: store.url.deletingLastPathComponent())
    }
}
