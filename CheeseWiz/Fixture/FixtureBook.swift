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
        /// The few cheeses, in memory, with a recipe on all of them that batches follow.
        case recipes
        /// Two cheeses, in memory: one with regions too far apart for one map, and one with
        /// two regions on one spot.
        case regions
        /// The few cheeses, in memory, the first with photos, which are added once it is open.
        case photos

        /// The settings of the app while a fixture book is open, such as the last page read.
        /// They are emptied when any of these books but `keptOnDisk` is opened.
        static let suite = "CheeseWizFixture"  // not displayed

        private static let flag = "-fixtureBook"  // not displayed

        /// Whether the app was launched with a fixture book.
        static var isAskedFor: Bool { ProcessInfo.processInfo.arguments.contains(flag) }

        /// Nil when the arguments ask for no fixture.
        init?(launchArguments: [String]) throws {
            guard let flag = launchArguments.firstIndex(of: Self.flag) else { return nil }
            let name = launchArguments.dropFirst(flag + 1).first ?? ""
            guard let fixture = FixtureBook(rawValue: name) else {
                throw FixtureBookError.unknownName(name)
            }
            self = fixture
        }

        @MainActor
        func open() throws -> OpenBook {
            guard let defaults = UserDefaults(suiteName: Self.suite) else {
                throw FixtureBookError.noDefaults(Self.suite)
            }
            let folder = URL.temporaryDirectory.appending(path: Self.suite)
            if self != .keptOnDisk {
                defaults.removePersistentDomain(forName: Self.suite)
                if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: folder)
                }
            }
            let lastPageRead = LastPageRead(defaults: defaults)
            let exportFolder = folder.appending(path: "Exports")  // not displayed
            let container: ModelContainer
            switch self {
            case .firstLaunch:
                return try .atLaunch(
                    arguments: [], applicationSupport: folder, exportFolder: exportFolder,
                    defaults: defaults
                )
            case .unfilled:
                return try OpenBook(
                    container: BookContainer.make(at: .inMemory, sync: .off),
                    lastPageRead: lastPageRead,
                    starterContent: {
                        throw BundledFileError.notFound("StarterSet.json")  // not displayed
                    }
                )
            case .cheeses, .empty, .fullDisk, .recipes, .regions, .photos:
                container = try BookContainer.make(at: .inMemory, sync: .off)
            case .newOnDisk, .keptOnDisk:
                container = try OpenBook.container(in: folder)
            }
            if self != .empty, self != .keptOnDisk {
                let book = Book(container: container)
                if self == .regions {
                    try FixtureRegions.add(to: book)
                } else {
                    try FixtureCheese.addAll(to: book)
                }
                if self == .recipes { try FixtureRecipes.add(to: book) }
                try book.save()
            }
            let openBook = try OpenBook(
                container: container,
                lastPageRead: lastPageRead,
                exportFolder: exportFolder,
                save: { book in
                    if self == .fullDisk { throw CocoaError(.fileWriteOutOfSpace) }
                    try book.save()
                }
            )
            if self == .photos { try FixturePhotos.add(to: openBook) }
            return openBook
        }
    }

    enum FixtureBookError: Error {
        case unknownName(String)
        case noDefaults(String)
        case noFile(String)
    }
#endif
