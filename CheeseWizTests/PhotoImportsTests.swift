import CheeseWizCore
import Foundation
import ImageIO
import SwiftUI
import Synchronization
import Testing

@testable import CheeseWiz

/// Photos on their way into the open book. The files are those of `FixturePhotos`: two that
/// are whole, and between them one that breaks off.
///
/// One at a time, for the reason `PhotoTests` gives in the core's tests.
@MainActor
@Suite(.serialized)
struct PhotoImportsTests {
    private func chosenFiles() throws -> [ChosenPhoto] {
        try FixturePhotos.files().map { ChosenPhoto($0) }
    }

    @Test func aPhotoIsKeptWithItsOriginalWhenTheAppIsOpenedAgain() async throws {
        let test = try TestOpenBook(cheeses: "Comté")
        let comte = try #require(test.book.lastPage)
        try await test.book.photoImports.add(chosenFiles(), to: .cheese(comte), in: test.book).value

        let reopened = try test.reopened()
        let page = try #require(reopened.lastPage)
        let photos = reopened.snapshot.pagePhotos(of: page)
        #expect(photos.all.map(\.caption) == ["Wedge", "Rind"])
        #expect(photos.defaultPhoto?.caption == "Wedge")
        for photo in photos.all {
            let original = try #require(photo.original?.imageData)
            #expect(CGImageSourceCreateWithData(original as CFData, nil).map(CGImageSourceGetCount) == 1)
            #expect(photo.takenOn != nil)
            guard case .image = await ThumbnailCache.shared.thumbnail(of: photo) else {
                Issue.record("the thumbnail of \(photo.caption) cannot be drawn")
                continue
            }
        }
    }

    // MARK: Refusals

    @Test func aRefusedFileIsNamedAndLeavesTheOthersIn() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        try await imports.add(chosenFiles(), to: .cheese(brie), in: test.book).value

        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 2)
        let refusals = imports.refusals(for: .cheese(brie))
        #expect(refusals.map(\.message) == ["“Torn.jpg” was not added."])
        #expect(refusals.map(\.reason) == ["The file is damaged, or part of it is missing."])
        #expect(test.book.troubles.isEmpty)
        // It is told on the page it was meant for.
        let comte = try #require(test.book.snapshot.cheeses.last)
        #expect(imports.refusals(for: .cheese(comte)).isEmpty)

        imports.dismiss(try #require(refusals.first))
        #expect(imports.refusals(for: .cheese(brie)).isEmpty)
    }

    @Test func aFileThatIsNotThereIsRefusedByItsName() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        let missing = ChosenPhoto(URL.temporaryDirectory.appending(path: "Nowhere.jpg"))
        let unnamed = ChosenPhoto(name: nil) { throw ChosenPhotoError.notHandedOver(nil) }
        await test.book.photoImports.add([missing, unnamed], to: .cheese(brie), in: test.book).value
        let refusals = test.book.photoImports.refusals(for: .cheese(brie))
        #expect(refusals.map(\.message) == ["“Nowhere.jpg” was not added.", "“Photo 2” was not added."])
        #expect(refusals.last?.reason.hasPrefix("The Photos app did not hand it over.") == true)
    }

    @Test func photosRefusedForOneReasonShareARow() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        let torn = try chosenFiles()[1]
        let text = ChosenPhoto(name: "Notes.txt") {
            ChosenPhoto.File(name: "Notes.txt", data: Data("no picture".utf8))
        }
        await imports.add([torn, text, torn], to: .cheese(brie), in: test.book).value
        await imports.add([torn], to: .cheese(brie), in: test.book).value
        let refusals = imports.refusals(for: .cheese(brie))
        #expect(refusals.map(\.message) == ["3 photos were not added.", "“Notes.txt” was not added."])
        // A text will not become a picture, and offers no second try.
        #expect(refusals.map(\.photos.count) == [3, 0])
    }

    @Test func aPhotoRefusedForAReasonThatPassesCanBeTriedAgain() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        let wedge = try chosenFiles()[0]
        test.disk.isFull = true
        await imports.add([wedge], to: .cheese(brie), in: test.book).value
        #expect(test.book.snapshot.pagePhotos(of: brie).all.isEmpty)
        let refusal = try #require(imports.refusals(for: .cheese(brie)).first)
        #expect(refusal.message == "“Wedge.jpg” was not added.")

        test.disk.isFull = false
        imports.tryAgain(refusal, for: .cheese(brie), in: test.book)
        #expect(imports.refusals(for: .cheese(brie)).isEmpty)
        #expect(imports.count(beingAddedTo: .cheese(brie)) == 1)
        try await wait { imports.count(beingAddedTo: .cheese(brie)) == 0 }
        #expect(test.book.snapshot.pagePhotos(of: brie).all.map(\.caption) == ["Wedge"])
        #expect(imports.refusals(for: .cheese(brie)).isEmpty)
    }

    /// Of a photo just taken there is no other, whatever is wrong with it.
    @Test func aPhotoThatExistsNowhereElseIsAlwaysOfferedAgain() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        let taken = ChosenPhoto(name: nil, isOnlyCopy: true) {
            ChosenPhoto.File(name: "Photo", data: Data("no picture".utf8))
        }
        await imports.add([taken], to: .cheese(brie), in: test.book).value
        let refusal = try #require(imports.refusals(for: .cheese(brie)).first)
        #expect(refusal.message == "The new picture was not added, and it is saved nowhere else.")
        #expect(refusal.photos.count == 1)
        #expect(refusal.countOfOnlyCopies == 1)
        #expect(imports.countAtRisk == 1)
        imports.dismiss(refusal)
        #expect(imports.countAtRisk == 0)
    }

    /// The row comes back whenever its page does.
    @Test func aRefusalIsSaidAloudOnceAndAgainWhenItGrows() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        var told: [String] = []
        func showPage() throws {
            let hosted = try HostedView(
                PhotoImportRows(book: test.book, owner: .cheese(brie))
                    .environment(\.announcer, Announcer { told.append($0) }),
                size: CGSize(width: 400, height: 300)
            )
            hosted.close()
        }
        let torn = try chosenFiles()[1]
        await imports.add([torn], to: .cheese(brie), in: test.book).value
        let reason = "The file is damaged, or part of it is missing."
        try showPage()
        try await wait { !told.isEmpty }
        try showPage()
        #expect(told == ["“Torn.jpg” was not added. \(reason)"])
        await imports.add([torn], to: .cheese(brie), in: test.book).value
        try showPage()
        try await wait { told.count > 1 }
        #expect(told.last == "2 photos were not added. \(reason)")
        #expect(told.count == 2)
    }

    // MARK: While photos are being read

    @Test func aPageTurnedDuringAnImportStillGetsItsPhotos() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = try #require(test.book.lastPage)
        let importer = HeldImporter()
        let imports = PhotoImports(importer: importer)
        let adding = try imports.add(chosenFiles(), to: .cheese(brie), in: test.book)
        await importer.waitUntilAsked()
        #expect(imports.count(beingAddedTo: .cheese(brie)) == 3)

        test.book.turnPage(.next)
        let comte = try #require(test.book.lastPage)
        #expect(comte.name == "Comté")
        #expect(imports.count(beingAddedTo: .cheese(comte)) == 0)

        await importer.goOn()
        await adding.value
        #expect(imports.count(beingAddedTo: .cheese(brie)) == 0)
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 2)
        #expect(test.book.snapshot.pagePhotos(of: comte).all.isEmpty)
        #expect(test.book.place == .page(comte))
    }

    /// The first is being read when the page goes. Those after it are not read at all.
    @Test(arguments: [false, true])
    func aPageDeletedDuringAnImportRefusesItsPhotosTogether(forGood: Bool) async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = try #require(test.book.lastPage)
        let importer = HeldImporter()
        let imports = PhotoImports(importer: importer)
        let adding = try imports.add(chosenFiles(), to: .cheese(brie), in: test.book)
        await importer.waitUntilAsked()
        test.book.delete(brie)
        if forGood { test.book.change { try $0.deletePermanently(brie) } }

        await importer.goOn()
        await adding.value
        #expect(await importer.askedCount == 1)
        #expect(test.book.troubles.isEmpty)
        #expect(test.book.snapshot.cheeses.map(\.name) == ["Comté"])
        guard !forGood else { return }
        test.book.change { try $0.restore(brie) }
        #expect(test.book.snapshot.pagePhotos(of: brie).all.isEmpty)
        let refusals = imports.refusals(for: .cheese(brie))
        #expect(refusals.map(\.message) == ["3 photos were not added."])

        // The page is back, and so are its photos when they are asked for.
        imports.tryAgain(try #require(refusals.first), for: .cheese(brie), in: test.book)
        try await wait { imports.count(beingAddedTo: .cheese(brie)) == 0 }
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 2)
    }

    @Test func aPhotoThatComesWhileANameIsTypedSavesNothingOfItAndMovesNoPage() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = try #require(test.book.lastPage)
        #expect(test.book.snapshot.pageNumber(of: brie) == 1)
        test.book.rename(brie, to: "Zie")
        let wedge = try chosenFiles()[0]
        await test.book.photoImports.add([wedge], to: .cheese(brie), in: test.book).value
        #expect(test.book.hasUnsavedEdits)
        #expect(try test.savedNames() == ["Brie", "Comté"])
        #expect(test.book.snapshot.pageNumber(of: brie) == 1)

        test.book.saveEdits()
        #expect(try test.savedNames() == ["Comté", "Zie"])
        #expect(test.book.snapshot.pageNumber(of: brie) == 2)
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 1)
    }

    /// The pause has saved the name, so nothing is unsaved, and the cursor is still in it. The
    /// half-typed name takes its place in the order, and the reader stays on its page.
    @Test func aPhotoThatComesAfterAPauseInTheTypingShowsAtOnceOnThePageThatStays() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = try #require(test.book.lastPage)
        test.book.rename(brie, to: "Zie")
        test.book.saveAtPause()
        #expect(test.book.snapshot.pageNumber(of: brie) == 1)
        let wedge = try chosenFiles()[0]
        await test.book.photoImports.add([wedge], to: .cheese(brie), in: test.book).value
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 1)
        #expect(test.book.snapshot.pageNumber(of: brie) == 2)
        #expect(test.book.place == .page(brie))
    }

    @Test func aPhotoThatComesBetweenTwoLettersShowsAtTheNextPauseAndOnlyThen() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = try #require(test.book.lastPage)
        test.book.rename(brie, to: "Zi")
        let wedge = try chosenFiles()[0]
        await test.book.photoImports.add([wedge], to: .cheese(brie), in: test.book).value
        #expect(test.book.snapshot.pageNumber(of: brie) == 1)
        test.book.saveAtPause()
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 1)
        #expect(test.book.snapshot.pageNumber(of: brie) == 2)
        #expect(test.book.place == .page(brie))

        // The next pause has no photo to show, and reads nothing.
        test.book.rename(brie, to: "Ab")
        test.book.saveAtPause()
        #expect(test.book.snapshot.pageNumber(of: brie) == 2)
    }

    /// `PhotoImporter` reads them one at a time and off the main thread; its own tests see to
    /// that.
    @Test func photosChosenForTwoPagesAtOnceAllCome() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let imports = test.book.photoImports
        let cheeses = test.book.snapshot.cheeses
        let tasks = try cheeses.map { try imports.add(chosenFiles(), to: .cheese($0), in: test.book) }
        for task in tasks { await task.value }
        #expect(cheeses.map { test.book.snapshot.pagePhotos(of: $0).all.count } == [2, 2])
    }

    // MARK: Files that do not come

    @Test func aFileThatNeverComesHoldsUpOnlyThoseChosenWithIt() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        let wedge = try chosenFiles()[0]
        let held = imports.add([.neverComing(), wedge], to: .cheese(brie), in: test.book)
        await imports.add([wedge], to: .cheese(brie), in: test.book).value
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 1)
        #expect(imports.count(beingAddedTo: .cheese(brie)) == 2)

        imports.cancel(for: .cheese(brie))
        try await waitForEnd(of: held)
        #expect(imports.count(beingAddedTo: .cheese(brie)) == 0)
        #expect(imports.refusals(for: .cheese(brie)).isEmpty)
        #expect(test.book.snapshot.pagePhotos(of: brie).all.count == 1)
    }

    @Test func aPhotoThatIsCanceledWhileItIsReadIsNotAdded() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let importer = HeldImporter()
        let imports = PhotoImports(importer: importer)
        let cheeses = test.book.snapshot.cheeses
        let tasks = try cheeses.map { try imports.add(chosenFiles(), to: .cheese($0), in: test.book) }
        await importer.waitUntilAsked()
        imports.cancel(for: .cheese(cheeses[0]))
        await importer.goOn()
        for task in tasks { await task.value }
        #expect(cheeses.map { test.book.snapshot.pagePhotos(of: $0).all.count } == [0, 2])
        #expect(imports.refusals(for: .cheese(cheeses[0])).isEmpty)
    }

    @Test func aPhotoThatExistsNowhereElseIsNotLostByCancel() async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let imports = test.book.photoImports
        let brie = try #require(test.book.lastPage)
        let photos = try [.neverComing(), chosenFiles()[0], .neverComing(isOnlyCopy: true)]
        let adding = imports.add(photos, to: .cheese(brie), in: test.book)
        #expect(imports.countAtRisk == 3)
        imports.cancel(for: .cheese(brie))
        try await waitForEnd(of: adding)
        #expect(imports.countAtRisk == 1)
        let refusals = imports.refusals(for: .cheese(brie))
        #expect(refusals.map(\.reason) == ["Adding it was canceled."])
        #expect(refusals.first?.photos.count == 1)
    }

    /// iOS lets an app that is left go on only while it says that it has something to finish.
    @Test func theAppIsKeptAwakeForAsLongAsPhotosAreOnTheirWay() async throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        var asked: [Bool] = []
        let imports = PhotoImports(importer: PhotoImporter()) { asked.append($0) }
        let cheeses = test.book.snapshot.cheeses
        imports.add([.neverComing()], to: .cheese(cheeses[0]), in: test.book)
        #expect(asked.last == true)
        try await imports.add(chosenFiles(), to: .cheese(cheeses[1]), in: test.book).value
        // Again for each photo, since iOS grants no more than half a minute at a time.
        #expect(asked.count > 3)
        #expect(!asked.contains(false))
        imports.cancel(for: .cheese(cheeses[0]))
        #expect(asked.last == false)
    }

    // MARK: Words

    @Test func everyReasonForARefusalHasASentenceOfItsOwn() {
        let sentences = PhotoImportError.allCases.map { String(localized: $0.reason) }
        #expect(Set(sentences).count == PhotoImportError.allCases.count)
        #expect(sentences.allSatisfy { $0.hasSuffix(".") })
    }

    /// A task that waits for a file that never comes would hold up the tests for good.
    private func waitForEnd(of task: Task<Void, Never>) async throws {
        var hasEnded = false
        Task {
            await task.value
            hasEnded = true
        }
        try await wait { hasEnded }
    }

    private func wait(until isTrue: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(30)
        while !isTrue() {
            try #require(ContinuousClock.now < limit, "what the test waits for did not come")
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
