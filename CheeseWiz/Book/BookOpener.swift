import CheeseWizCore
import Foundation
import Observation
import SwiftData

/// Opens the book, and holds the reason when it will not open.
@MainActor
@Observable
final class BookOpener {
    /// The one the app shows, and that the Mac's app delegate saves.
    static let atLaunch = BookOpener { try OpenBook.atLaunch() }

    enum State {
        case open(OpenBook)
        case unreadable(any Error)
    }

    private(set) var state: State
    @ObservationIgnored private let open: @MainActor () throws -> OpenBook

    init(open: @escaping @MainActor () throws -> OpenBook) {
        self.open = open
        state = Self.state(opening: open)
    }

    func tryAgain() {
        state = Self.state(opening: open)
    }

    private static func state(opening open: @MainActor () throws -> OpenBook) -> State {
        do {
            return .open(try open())
        } catch {
            return .unreadable(error)
        }
    }
}

extension OpenBook {
    /// The reader's own book, made with the starter cheeses at the first launch, or in a
    /// debug build the one a launch argument asks for. The app passes nothing: the
    /// parameters let a test launch as a new install does and leave the reader's book alone.
    static func atLaunch(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        applicationSupport: URL = .applicationSupportDirectory,
        exportFolder: URL = PhotoExports.folder,
        defaults: UserDefaults = .standard
    ) throws -> OpenBook {
        #if DEBUG
            if let fixture = try FixtureBook(launchArguments: arguments) {
                return try fixture.open(atPage: arguments.contains(FixtureBook.pageFlag))
            }
        #endif
        PhotoExports.remove(exportFolder)
        return try OpenBook(
            container: container(in: applicationSupport.appending(path: "Book")),  // not displayed
            lastPageRead: LastPageRead(defaults: defaults),
            starterContent: { try StarterContent(set: .bundled(), photos: .bundled()) },
            exportFolder: exportFolder
        )
    }

    /// The store kept in this folder, which is made if it is not there.
    static func container(in folder: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = folder.appending(path: "Book.store")  // not displayed
        return try BookContainer.make(at: .onDisk(store), sync: .off)
    }
}
