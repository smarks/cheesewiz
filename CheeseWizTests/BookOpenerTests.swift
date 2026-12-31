import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

@MainActor
struct BookOpenerTests {
    /// `atLaunch` is what the app itself calls. Here it gets the arguments of an app opened
    /// from the Home Screen, and a place where no book has ever been.
    @Test func aNewInstallOpensWithTheStarterCheesesAndADeletedOneStaysDeleted() throws {
        let install = try NewInstall()
        let first = try install.launch()
        #expect(first.snapshot.cheeses.count == 40)
        #expect(first.place == .home)
        #expect(first.lastPage == nil)
        #expect(first.troubles.isEmpty)
        for cheese in first.snapshot.cheeses {
            #expect(cheese.hasNameToShow)
            #expect(!cheese.about.isEmpty, "\(cheese.name) has no description")
            let empty = CheeseValues(of: cheese, in: first).rows.filter(\.names.isEmpty)
            #expect(empty.map(\.kind.key) == ["tag"], "on the page of \(cheese.name)")
        }

        let untouched = try install.launch()
        #expect(untouched.pageIdentifiers == first.pageIdentifiers)

        let deleted = try #require(untouched.snapshot.cheeses.first)
        untouched.delete(deleted)
        for _ in 1...2 {
            let later = try install.launch()
            #expect(later.pageIdentifiers == Array(first.pageIdentifiers.dropFirst()))
            #expect(later.troubles.isEmpty)
        }
    }

    /// A store that cannot be read is left alone, and opens once it can be.
    @Test func anUnreadableStoreIsReportedAndOpensWhenItIsPutRight() throws {
        let install = try NewInstall()
        let folder = install.applicationSupport.appending(path: "Book")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = folder.appending(path: "Book.store")
        let damage = Data("This is not a store. ".utf8 + Data(count: 4_096))
        try damage.write(to: store)

        let opener = BookOpener(open: install.launch)
        #expect(opener.openBook == nil)
        opener.tryAgain()
        guard case .unreadable(let error) = opener.state else {
            Issue.record("the store that is damaged was opened")
            return
        }
        #expect(error.reasonInWords == String(localized: .reasonStoreUnreadable))
        #expect(try Data(contentsOf: store) == damage)

        try FileManager.default.removeItem(at: store)
        opener.tryAgain()
        let book = try #require(opener.openBook)
        #expect(book.snapshot.cheeses.count == 40)
        #expect(book.troubles.isEmpty)
    }

    /// Until then the app they were shared with may still be reading them.
    @Test func photosExportedTheLastTimeAreRemovedAtLaunch() async throws {
        let install = try NewInstall()
        let first = try install.launch()
        let photo = try #require(first.snapshot.cheeses.flatMap(first.snapshot.gallery).first)
        let gallery = PhotoExports.Gallery(page: UUID(), name: "", visit: UUID())
        await first.photoExports.share([photo], from: gallery).value
        let file = try #require(first.photoExports.shares.first?.files.first)
        #expect(FileManager.default.fileExists(atPath: file.path))
        _ = try install.launch()
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func theFixtureIsOpenedOnlyWhenItsArgumentIsThere() throws {
        #expect(try FixtureBook(launchArguments: ["CheeseWiz"]) == nil)
        #expect(try FixtureBook(launchArguments: ["CheeseWiz", "-fixtureBook", "empty"]) == .empty)
        #expect(throws: FixtureBookError.self) {
            try FixtureBook(launchArguments: ["CheeseWiz", "-fixtureBook", "forty"])
        }
        #expect(throws: FixtureBookError.self) {
            try FixtureBook(launchArguments: ["CheeseWiz", "-fixtureBook"])
        }
    }
}

/// A device the app has just been put on: no book, and no page last read.
@MainActor
private final class NewInstall {
    let applicationSupport = URL.temporaryDirectory
        .appending(path: "CheeseWizTests-\(UUID().uuidString)")
    var exportFolder: URL { applicationSupport.appending(path: "Exports") }
    private let defaults: UserDefaults

    init() throws {
        defaults = try TestOpenBook.emptyDefaults()
    }

    func launch() throws -> OpenBook {
        try OpenBook.atLaunch(
            arguments: ["CheeseWiz"],
            applicationSupport: applicationSupport,
            exportFolder: exportFolder,
            defaults: defaults
        )
    }

    deinit {
        do {
            try FileManager.default.removeItem(at: applicationSupport)
        } catch {
            Issue.record(error)
        }
    }
}

extension BookOpener {
    fileprivate var openBook: OpenBook? {
        if case .open(let book) = state { book } else { nil }
    }
}
