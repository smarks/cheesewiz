import CheeseWizCore
import Foundation
import SwiftData
import Testing

@testable import CheeseWiz

/// A book on a disk that can be made to fail, open, with a last page read of its own. The
/// tests keep that under one name, cleared here, and so leave one file behind and not one
/// each. The tests that read it can share it because each runs from start to end on the
/// main actor, where no other can come between.
@MainActor
final class TestOpenBook {
    final class Disk {
        var isFull = false
        var isUnreadable = false
    }

    /// The file of starter cheeses that ships with the app.
    final class StarterFile {
        var isMissing = false

        func content() throws -> StarterContent {
            if isMissing { throw FileIsMissing() }
            return try StarterContent(set: .bundled(), photos: .none)
        }
    }

    /// Where the store is, for as long as a book opened from it is there.
    private final class Folder {
        let url = URL.temporaryDirectory.appending(path: "CheeseWizTests-\(UUID().uuidString)")

        deinit {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                Issue.record(error)
            }
        }
    }

    let book: OpenBook
    let disk: Disk
    private let starterFile: StarterFile?
    private let folder = Folder()
    private let container: ModelContainer
    /// What the open book is a screen's view of, for a change no screen can make yet.
    let records: Book
    let lastPageRead: LastPageRead

    /// Without a starter file, the book has only the cheeses named. It is turned to page 1,
    /// as most tests are about a page; the app itself opens it on Home.
    init(
        cheeses names: String...,
        starterFile: StarterFile? = nil,
        disk: Disk = Disk(),
        opensAtPage: Bool = true
    ) throws {
        self.disk = disk
        self.starterFile = starterFile
        container = try OpenBook.container(in: folder.url)
        records = Book(container: container)
        for name in names { records.addCheese(named: name) }
        try records.save()
        lastPageRead = LastPageRead(defaults: try Self.emptyDefaults())
        book = try Self.open(container, lastPageRead, starterFile, disk, folder)
        if opensAtPage, let first = book.snapshot.cheeses.first { book.turn(to: first) }
    }

    /// The same book opened again as at the next launch: read from the disk, by a
    /// container that knows nothing of this one's unsaved changes.
    func reopened() throws -> OpenBook {
        try Self.open(
            OpenBook.container(in: folder.url), lastPageRead, starterFile, disk, folder)
    }

    private static func open(
        _ container: ModelContainer,
        _ lastPageRead: LastPageRead,
        _ starterFile: StarterFile?,
        _ disk: Disk,
        _ folder: Folder
    ) throws -> OpenBook {
        try OpenBook(
            container: container,
            lastPageRead: lastPageRead,
            starterContent: starterFile?.content,
            exportFolder: folder.url.appending(path: "Exports"),
            read: { records in
                if disk.isUnreadable { throw DiskIsUnreadable() }
                return try records.snapshot()
            },
            save: { records in
                if disk.isFull { throw DiskIsFull() }
                // Keeps the folder for as long as the book.
                try withExtendedLifetime(folder) { try records.save() }
            }
        )
    }

    static func emptyDefaults() throws -> UserDefaults {
        let suiteName = "CheeseWizTests"
        guard let defaults = UserDefaults(suiteName: suiteName) else { throw NoDefaults() }
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    /// The cheeses on disk, by name, read by a context of their own.
    func saved() throws -> [Cheese] {
        try ModelContext(container).fetch(FetchDescriptor(sortBy: [SortDescriptor(\Cheese.name)]))
    }

    func savedNames() throws -> [String] {
        try saved().map(\.name)
    }
}

struct DiskIsFull: Error {}
struct DiskIsUnreadable: Error {}
struct FileIsMissing: Error {}
struct NoDefaults: Error {}
