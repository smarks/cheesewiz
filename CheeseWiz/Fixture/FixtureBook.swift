#if DEBUG
    import CheeseWizCore
    import Foundation
    import SwiftData

    /// A book for the UI tests, and for looking at the app, opened by the launch argument
    /// `-fixtureBook` with one of these names after it. It never touches the reader's own
    /// book or their last page read. A release build has neither this nor its cheeses.
    enum FixtureBook: String {
        /// A few cheeses, in memory.
        case cheeses
        /// No cheeses, in memory.
        case empty
        /// The book of a first launch: new, on disk, with the starter cheeses.
        case firstLaunch
        /// The book of a first launch, in memory, when the file of starter cheeses is gone.
        case unfilled
        /// The few cheeses, in memory, in a book that cannot be saved.
        case fullDisk
        /// The few cheeses, on disk, replacing what was there before.
        case newOnDisk
        /// The book on disk as `newOnDisk` and the changes since have left it.
        case keptOnDisk

        /// Nil when the arguments ask for no fixture.
        init?(launchArguments: [String]) throws {
            guard let flag = launchArguments.firstIndex(of: "-fixtureBook")  // not displayed
            else { return nil }
            let name = launchArguments.dropFirst(flag + 1).first ?? ""
            guard let fixture = FixtureBook(rawValue: name) else {
                throw FixtureBookError.unknownName(name)
            }
            self = fixture
        }

        @MainActor
        func open() throws -> OpenBook {
            let suite = "CheeseWizFixture"  // not displayed
            guard let defaults = UserDefaults(suiteName: suite) else {
                throw FixtureBookError.noDefaults(suite)
            }
            let folder = URL.temporaryDirectory.appending(path: suite)
            if self != .keptOnDisk {
                defaults.removePersistentDomain(forName: suite)
                if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: folder)
                }
            }
            let lastPageRead = LastPageRead(defaults: defaults)
            let container: ModelContainer
            switch self {
            case .firstLaunch:
                return try .atLaunch(arguments: [], applicationSupport: folder, defaults: defaults)
            case .unfilled:
                return try OpenBook(
                    container: BookContainer.make(at: .inMemory, sync: .off),
                    lastPageRead: lastPageRead,
                    starterContent: {
                        throw BundledFileError.notFound("StarterSet.json")  // not displayed
                    }
                )
            case .cheeses, .empty, .fullDisk:
                container = try BookContainer.make(at: .inMemory, sync: .off)
            case .newOnDisk, .keptOnDisk:
                container = try OpenBook.container(in: folder)
            }
            if self != .empty, self != .keptOnDisk {
                let book = Book(container: container)
                try FixtureCheese.addAll(to: book)
                try book.save()
            }
            return try OpenBook(
                container: container,
                lastPageRead: lastPageRead,
                save: { book in
                    if self == .fullDisk { throw CocoaError(.fileWriteOutOfSpace) }
                    try book.save()
                }
            )
        }
    }

    enum FixtureBookError: Error {
        case unknownName(String)
        case noDefaults(String)
        case noFile(String)
    }
#endif
