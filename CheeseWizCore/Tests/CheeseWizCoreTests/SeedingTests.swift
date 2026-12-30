import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// Seeding the starter cheeses, receipts, and bringing starter cheeses back.
struct SeedingTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    private func page(_ name: String) throws -> Cheese {
        try #require(try book.snapshot().cheeses.first { $0.name == name }, "no page named \(name)")
    }

    private func pages() throws -> [String] {
        try book.snapshot().cheeses.map(\.name)
    }

    private func ticks(on name: String) throws -> [String] {
        try book.snapshot().values(tickedOn: try page(name)).map(\.name)
    }

    private func gallery(of name: String) throws -> [String] {
        try book.snapshot().gallery(of: try page(name)).compactMap(\.starterKey).sorted()
    }

    private func receipts() throws -> [Int] {
        try testBook.context.fetch(FetchDescriptor<StarterReceipt>()).map(\.starterVersion).sorted()
    }

    private func count<Record: PersistentModel>(_ model: Record.Type) throws -> Int {
        try testBook.context.fetchCount(FetchDescriptor<Record>())
    }

    private func remove(_ target: RemovalTarget, by action: RemovalAction = .remove) {
        testBook.insert(Removal(target: target, action: action, createdDate: moment(1)))
    }

    private func starter(_ key: String) throws -> RemovalTarget {
        .starter(try StarterKey(key))
    }

    // MARK: A first seeding

    @Test func theBundledSetSeedsFortyPagesEachWithItsValues() throws {
        let content = try StarterContent(set: .bundled(), photos: .none)
        #expect(try book.seed(content, at: moment(100)))

        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses.count == 40)
        #expect(try count(AttributeValue.self) == 62)
        for entry in content.set.cheeses {
            let cheese = try #require(snapshot.cheeses.first { $0.starterKey == entry.id })
            #expect(cheese.name == entry.name)
            #expect(cheese.about == entry.about)
            #expect(cheese.createdDate == moment(100))
            #expect(
                Set(snapshot.values(tickedOn: cheese).compactMap(\.starterKey))
                    == Set(entry.values.map(\.key.text))
            )
            #expect(snapshot.pagePhotos(of: cheese).defaultPhoto == nil)
        }
        let regions = snapshot.values(ofKind: try testBook.kind("region"))
        #expect(regions.count == 38)
        #expect(regions.allSatisfy { $0.place != nil })
        #expect(try receipts() == [1])
    }

    @Test func aSeededBookIsSavedWhole() throws {
        try book.seed(try StarterFixture.content())
        try book.save()

        #expect(try testBook.saved(Cheese.self).compactMap(\.starterKey).sorted()
            == ["cheese.chevre", "cheese.comte"])
        #expect(try testBook.saved(AttributeValue.self).compactMap(\.starterKey).sorted()
            == ["milk.cow", "milk.goat", "region.jura"])
        #expect(try testBook.saved(Photo.self).compactMap(\.starterKey).sorted()
            == ["photo.comte-1", "photo.comte-2"])
        #expect(try testBook.saved(PhotoOriginal.self).count == 2)
        #expect(try testBook.saved(StarterReceipt.self).map(\.starterVersion) == [1])
    }

    @Test func aStarterValueIsSeededWithItsKindItsNameAndItsPlace() throws {
        try book.seed(try StarterFixture.content(), at: moment(100))
        let snapshot = try book.snapshot()
        let jura = try #require(snapshot.values(ofKind: try testBook.kind("region")).first)
        #expect(jura.name == "Jura, France")
        #expect(jura.starterKey == "region.jura")
        #expect(jura.createdDate == moment(100))
        #expect(try jura.place == RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000))
        let cow = try #require(snapshot.values(ofKind: try testBook.kind("milk")).first)
        #expect(cow.name == "Cow")
        #expect(cow.place == nil)
    }

    @Test func aStarterPhotoIsSeededWithItsImageAndWhatItsLicenseAsks() throws {
        try book.seed(try StarterFixture.content(), at: moment(100))
        let comte = try page("Comté")
        let photos = try book.snapshot().gallery(of: comte).sorted { ($0.starterKey ?? "") < ($1.starterKey ?? "") }

        #expect(photos.compactMap(\.starterKey) == ["photo.comte-1", "photo.comte-2"])
        let first = try #require(photos.first)
        #expect(first.caption == "Caption of comte-1.")
        #expect(first.credit == "Author of comte-1")
        #expect(first.license == "CC BY 4.0")
        #expect(first.licenseURL == URL(string: "https://licenses.example/by/4.0"))
        #expect(first.sourceURL == URL(string: "https://photos.example/comte-1"))
        #expect(first.changesMade == "Resized.")
        #expect(first.createdDate == moment(100))
        #expect(first.original?.imageData == Data("comte-1.jpg".utf8))
        #expect(first.thumbnail == Data("thumbnail of comte-1.jpg".utf8))
        #expect(photos[1].original?.imageData == Data("comte-2.jpg".utf8))
    }

    @Test func theFirstPhotoListedForACheeseIsItsDefaultAndACheeseWithNoneHasNone() throws {
        try book.seed(try StarterFixture.content())
        #expect(try defaultPhoto(of: try page("Comté"))?.starterKey == "photo.comte-1")
        #expect(try defaultPhoto(of: try page("Chèvre")) == nil)
        #expect(try gallery(of: "Chèvre") == [])
    }

    // MARK: Receipts

    @Test func aBookThatHasItsReceiptIsNotSeededAgainAndNothingIsWritten() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        try book.save()

        #expect(try book.seed(content) == false)
        #expect(!book.hasUnsavedChanges)
        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try receipts() == [1])
    }

    @Test func aReceiptThatCameFromAnotherDeviceStopsSeedingHere() throws {
        testBook.insert(StarterReceipt(starterVersion: 1))
        #expect(try book.seed(try StarterFixture.content()) == false)
        #expect(try pages() == [])
        #expect(try count(AttributeValue.self) == 0)
    }

    @Test func aBookWithNoReceiptGetsEveryVersionAndAReceiptForEach() throws {
        #expect(try book.seed(try StarterFixture.content(upTo: 2)))
        #expect(try pages() == ["Chèvre", "Comté", "Gouda"])
        #expect(try receipts() == [1, 2])
        #expect(try count(AttributeValue.self) == 4)
        // Each photo once: the one new in version 2 came with its cheese.
        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(try defaultPhoto(of: try page("Chèvre"))?.starterKey == "photo.chevre-1")
        #expect(try count(Photo.self) == 4)
    }

    @Test func aReceiptForALaterVersionOnlyLeavesTheEarlierOneToSeed() throws {
        testBook.insert(StarterReceipt(starterVersion: 2))
        #expect(try book.seed(try StarterFixture.content(upTo: 2)))
        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try receipts() == [1, 2])
    }

    // MARK: A later version

    @Test func aLaterVersionAddsOnlyWhatIsNewInIt() throws {
        try book.seed(try StarterFixture.content(), at: moment(100))
        let cow = try #require(try book.snapshot().values(ofKind: try testBook.kind("milk")).first)

        #expect(try book.seed(try StarterFixture.content(upTo: 2), at: moment(200)))

        #expect(try pages() == ["Chèvre", "Comté", "Gouda"])
        #expect(try count(Cheese.self) == 3)
        #expect(try count(AttributeValue.self) == 4)
        #expect(try receipts() == [1, 2])
        let gouda = try page("Gouda")
        #expect(gouda.createdDate == moment(200))
        // Ticked with the cow the book has had since version 1, not with another.
        #expect(try ticks(on: "Gouda") == ["Cow", "Firm"])
        #expect(gouda.attributeValues?.contains { $0 === cow } == true)
        #expect(try gallery(of: "Gouda") == ["photo.gouda-1"])
        #expect(try defaultPhoto(of: gouda)?.starterKey == "photo.gouda-1")
    }

    @Test func aPhotoNewInALaterVersionIsAddedToTheCheeseTheBookHas() throws {
        try book.seed(try StarterFixture.content())
        try book.seed(try StarterFixture.content(upTo: 2), at: moment(200))

        let chevre = try page("Chèvre")
        let photo = try #require(try book.snapshot().gallery(of: chevre).first)
        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(photo.createdDate == moment(200))
        #expect(photo.original?.imageData == Data("chevre-1.jpg".utf8))
        #expect(try gallery(of: "Comté") == ["photo.comte-1", "photo.comte-2"])
    }

    @Test func aLaterPhotoIsTheDefaultPictureOfACheeseThatHadNoPhotoAtAll() throws {
        try book.seed(try StarterFixture.content())
        let chevre = try page("Chèvre")
        #expect(try defaultPhoto(of: chevre) == nil)

        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(try defaultPhoto(of: chevre)?.starterKey == "photo.chevre-1")
    }

    /// The reader chose no picture for the page, or chose one, and seeding does not
    /// choose for them.
    @Test func aLaterPhotoIsNotMadeTheDefaultPictureOfACheeseThatHasAPhoto() throws {
        try book.seed(try StarterFixture.content())
        let chevre = try page("Chèvre")
        _ = try testBook.addPhoto(to: .tasting(try book.addTasting(to: chevre)))
        let comte = try page("Comté")
        let chosen = try #require(try book.snapshot().gallery(of: comte).last)
        try book.setDefaultPhoto(chosen, of: comte)

        try book.seed(try StarterFixture.content(upTo: 3))

        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(try defaultPhoto(of: chevre) == nil)
        #expect(try gallery(of: "Comté") == ["photo.comte-1", "photo.comte-2", "photo.comte-3"])
        #expect(try defaultPhoto(of: comte) === chosen)
    }

    /// The page names a default picture that is not in this store: a choice made on
    /// another device, whose photo is still on its way. Nothing writes another in its
    /// place.
    @Test func aLaterPhotoIsNotMadeTheDefaultOverOneNamedWhosePhotoHasNotArrived() throws {
        try book.seed(try StarterFixture.content())
        let chevre = try page("Chèvre")
        let chosenElsewhere = UUID()
        chevre.defaultPhotoIdentifier = chosenElsewhere

        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(chevre.defaultPhotoIdentifier == chosenElsewhere)
    }

    @Test func aLaterPhotoGoesToTheCopyCreatedFirstAndIsNotAddedTwice() throws {
        let second = try testBook.starterCheese("cheese.chevre", named: "Chèvre", created: 2)
        let first = try testBook.starterCheese("cheese.chevre", named: "Chèvre", created: 1)
        testBook.insert(StarterReceipt(starterVersion: 1))

        try book.seed(try StarterFixture.content(upTo: 2))
        #expect(first.photos?.compactMap(\.starterKey) == ["photo.chevre-1"])
        #expect(second.photos == [])

        // Another device's receipt for version 2 has not arrived, but its photo has.
        for receipt in try testBook.context.fetch(FetchDescriptor<StarterReceipt>())
        where receipt.starterVersion == 2 {
            testBook.context.delete(receipt)
        }
        #expect(try book.seed(try StarterFixture.content(upTo: 2)))
        #expect(first.photos?.count == 1)
        let ofChevre = try testBook.context.fetch(FetchDescriptor<Photo>())
            .filter { $0.starterKey == "photo.chevre-1" }
        #expect(ofChevre.count == 1)
    }

    /// A copy from another device can arrive ahead of its photos. Seeding a later
    /// version here does not make up for them: they are on their way.
    @Test func aLaterVersionAddsNoPhotoOfAnEarlierOne() throws {
        testBook.insert(StarterReceipt(starterVersion: 1))
        let comte = try testBook.starterCheese()

        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(comte.photos == [])
        #expect(try testBook.context.fetch(FetchDescriptor<Photo>()).compactMap(\.starterKey).sorted()
            == ["photo.gouda-1"])
    }

    /// The copy this device seeds is whole in itself: another device's copy, here
    /// already, is given nothing, and lends nothing.
    @Test func seedingBesideAnotherDevicesCopyLeavesThatCopyAsItIs() throws {
        let theirs = try testBook.starterCheese("cheese.chevre", named: "Chèvre", created: 1)
        let theirGoat = testBook.insert(
            try AttributeValue(starterKey: try StarterKey("milk.goat"), name: "Goat", createdDate: moment(1))
        )

        try book.seed(try StarterFixture.content(upTo: 2), at: moment(100))

        #expect(theirs.photos == [])
        #expect(theirs.attributeValues == [])
        #expect(theirGoat.cheeses == [])
        let copies = try testBook.context.fetch(FetchDescriptor<Cheese>()).filter { $0.starterKey == "cheese.chevre" }
        #expect(copies.count == 2)
        let ours = try #require(copies.first { $0 !== theirs })
        #expect(ours.photos?.compactMap(\.starterKey) == ["photo.chevre-1"])
        #expect(ours.attributeValues?.map(\.createdDate) == [moment(100)])
    }

    @Test func aLaterPhotoIsAddedToACheeseInDeletedAndToNoneThatIsGone() throws {
        try book.seed(try StarterFixture.content())
        let chevre = try page("Chèvre")
        try book.delete(chevre)
        let comte = try page("Comté")
        try book.delete(comte)
        try book.deletePermanently(comte)

        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(try pages() == ["Gouda"])
        try book.restore(chevre)
        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(try count(Photo.self) == 2)
    }

    @Test func aLaterCheeseGetsANewValueWhenTheBookHasNoCopyOfOneItIsTickedWith() throws {
        // The receipt for version 1 has arrived from another device ahead of its values.
        testBook.insert(StarterReceipt(starterVersion: 1))
        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(try pages() == ["Gouda"])
        #expect(try ticks(on: "Gouda") == ["Cow", "Firm"])
        #expect(try count(AttributeValue.self) == 2)
    }

    @Test func aLaterCheeseIsTickedWithTheValueItsCopyIsFoldedInto() throws {
        try book.seed(try StarterFixture.content(), at: moment(100))
        let milk = try testBook.kind("milk")
        let seeded = try #require(try book.snapshot().values(ofKind: milk).first { $0.name == "Cow" })
        let typed = try book.value(ofKind: milk, named: "Cow's milk")
        try book.merge(seeded, into: typed)

        try book.seed(try StarterFixture.content(upTo: 2))

        let gouda = try page("Gouda")
        #expect(gouda.attributeValues?.contains { $0 === typed } == true)
        #expect(gouda.attributeValues?.contains { $0 === seeded } == false)
        #expect(try ticks(on: "Gouda") == ["Cow's milk", "Firm"])
        #expect(try count(AttributeValue.self) == 5)
    }

    /// Two devices each seeded the value, and the pass has not yet folded the copies.
    @Test func ofTwoCopiesOfAValueALaterCheeseIsTickedWithTheOneCreatedFirst() throws {
        testBook.insert(StarterReceipt(starterVersion: 1))
        let cow = try StarterKey("milk.cow")
        let copies = try [2, 1, 3].map { seconds in
            testBook.insert(try AttributeValue(starterKey: cow, name: "Cow", createdDate: moment(seconds)))
        }

        try book.seed(try StarterFixture.content(upTo: 2))

        let ticked = try #require(try page("Gouda").attributeValues)
        #expect(ticked.filter { $0.starterKey == "milk.cow" } == [copies[1]])
        #expect(try count(AttributeValue.self) == 4)
    }

    @Test func twoStarterValuesMergedByHandAreTickedOnce() throws {
        try book.seed(try StarterFixture.content(upTo: 2))
        let snapshot = try book.snapshot()
        let cow = try #require(snapshot.values(ofKind: try testBook.kind("milk")).first { $0.name == "Cow" })
        let goat = try #require(snapshot.values(ofKind: try testBook.kind("milk")).first { $0.name == "Goat" })
        try book.merge(goat, into: cow)
        let both = """
            {"version": 3, "values": [
              {"key": "milk.cow", "kind": "milk", "name": "Cow", "since": 1},
              {"key": "milk.goat", "kind": "milk", "name": "Goat", "since": 1}],
             "cheeses": [{"key": "cheese.mixed", "name": "Mixed", "about": "",
                          "values": ["milk.cow", "milk.goat"], "since": 3}]}
            """
        let set = try StarterSet(decoding: Data(both.utf8), kinds: testBook.kinds)
        try book.seed(try StarterContent(set: set, photos: .none))

        #expect(try page("Mixed").attributeValues?.count == 1)
        #expect(try ticks(on: "Mixed") == ["Cow"])
    }

    // MARK: What was removed

    @Test(arguments: [RemovalAction.remove, .unknown("archive")])
    func seedingSkipsWhateverIsRemovedOrSetAside(action: RemovalAction) throws {
        remove(try starter("cheese.chevre"), by: action)
        remove(try starter("milk.cow"), by: action)
        remove(try starter("photo.comte-1"), by: action)
        remove(
            .starterTick(cheese: try StarterKey("cheese.gouda"), value: try StarterKey("texture.firm")),
            by: action
        )

        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(try pages() == ["Comté", "Gouda"])
        #expect(try count(Cheese.self) == 2)
        #expect(try testBook.context.fetch(FetchDescriptor<AttributeValue>()).compactMap(\.starterKey).sorted()
            == ["milk.goat", "region.jura", "texture.firm"])
        #expect(try testBook.context.fetch(FetchDescriptor<Photo>()).compactMap(\.starterKey).sorted()
            == ["photo.comte-2", "photo.gouda-1"])
        #expect(try defaultPhoto(of: try page("Comté"))?.starterKey == "photo.comte-2")
        #expect(try page("Comté").attributeValues?.compactMap(\.starterKey) == ["region.jura"])
        #expect(try page("Gouda").attributeValues == [])
        #expect(try receipts() == [1, 2])
    }

    @Test func aLaterVersionBringsBackNothingThatWasRemoved() throws {
        try book.seed(try StarterFixture.content())
        let snapshot = try book.snapshot()
        let cow = try #require(snapshot.values(ofKind: try testBook.kind("milk")).first { $0.name == "Cow" })
        try book.delete(cow)
        let comte = try page("Comté")
        try book.delete(comte)
        try book.deletePermanently(comte)
        remove(try starter("photo.chevre-1"))

        try book.seed(try StarterFixture.content(upTo: 2))

        #expect(try pages() == ["Chèvre", "Gouda"])
        #expect(try ticks(on: "Gouda") == ["Firm"])
        #expect(try page("Gouda").attributeValues?.compactMap(\.starterKey) == ["texture.firm"])
        #expect(try gallery(of: "Chèvre") == [])
        #expect(try testBook.context.fetch(FetchDescriptor<AttributeValue>()).filter { $0.starterKey == "milk.cow" }.count == 1)
    }

    @Test func aRestoredStarterKeyIsSeeded() throws {
        testBook.insert(Removal(target: try starter("cheese.comte"), action: .remove, createdDate: moment(1)))
        testBook.insert(Removal(target: try starter("cheese.comte"), action: .restore, createdDate: moment(2)))
        try book.seed(try StarterFixture.content())
        #expect(try pages() == ["Chèvre", "Comté"])
    }

    // MARK: All or nothing

    private struct UnreadableFile: Error, Equatable {
        let file: String
    }

    private func contentWithUnreadable(_ unreadable: String, upTo version: Int = 1) throws -> StarterContent {
        try StarterFixture.content(upTo: version) { file in
            guard file != unreadable else { throw UnreadableFile(file: file) }
            return StarterFixture.image(file)
        }
    }

    @Test func seedingThatFailsPartWayLeavesNothingAndNoReceipt() throws {
        let tasted = book.addCheese(named: "Tomme")
        try book.save()

        #expect(throws: UnreadableFile(file: "comte-2.jpg")) {
            try book.seed(try contentWithUnreadable("comte-2.jpg"))
        }

        #expect(try pages() == ["Tomme"])
        #expect(try count(AttributeValue.self) == 0)
        #expect(try count(Photo.self) == 0)
        #expect(try count(PhotoOriginal.self) == 0)
        #expect(try receipts() == [])
        try book.save()
        #expect(try testBook.saved(Cheese.self).map(\.recordIdentifier) == [tasted.recordIdentifier])
        #expect(try testBook.saved(AttributeValue.self).isEmpty)
        #expect(try testBook.saved(Photo.self).isEmpty)
        #expect(try testBook.saved(PhotoOriginal.self).isEmpty)
        #expect(try testBook.saved(StarterReceipt.self).isEmpty)

        // Seeded again once the file can be read, the book has each cheese once.
        #expect(try book.seed(try StarterFixture.content()))
        try book.save()
        #expect(try pages() == ["Chèvre", "Comté", "Tomme"])
        #expect(try testBook.saved(Cheese.self).count == 3)
        #expect(try testBook.saved(Photo.self).count == 2)
    }

    @Test func aLaterVersionThatFailsLeavesTheBookAsItWas() throws {
        try book.seed(try StarterFixture.content())
        try book.save()

        #expect(throws: UnreadableFile(file: "chevre-1.jpg")) {
            try book.seed(try contentWithUnreadable("chevre-1.jpg", upTo: 2))
        }

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try receipts() == [1])
        #expect(try count(AttributeValue.self) == 3)
        #expect(try count(Photo.self) == 2)
        try book.save()
        #expect(try testBook.saved(Cheese.self).count == 2)
        #expect(try testBook.saved(Photo.self).count == 2)
    }

    /// A photo made and taken back is still listed on its cheese until the next save. A
    /// second try must not count it as held, or it would skip the photo and still leave
    /// the receipt that says the version is whole.
    @Test func aPhotoTakenBackByAFailedSeedingIsMadeByASecondTryBeforeAnySave() throws {
        try book.seed(try StarterFixture.content())
        try book.save()
        let chevre = try page("Chèvre")

        #expect(throws: UnreadableFile(file: "comte-3.jpg")) {
            try book.seed(try contentWithUnreadable("comte-3.jpg", upTo: 3))
        }
        #expect(try gallery(of: "Chèvre") == [])
        // The picture it was given for a moment is not left named as its default.
        #expect(chevre.defaultPhotoIdentifier == nil)
        #expect(try receipts() == [1])

        #expect(try book.seed(try StarterFixture.content(upTo: 3)))
        try book.save()

        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(try defaultPhoto(of: chevre)?.starterKey == "photo.chevre-1")
        #expect(try gallery(of: "Comté") == ["photo.comte-1", "photo.comte-2", "photo.comte-3"])
        #expect(try receipts() == [1, 2, 3])
        #expect(try testBook.saved(Photo.self).compactMap(\.starterKey).sorted() == [
            "photo.chevre-1", "photo.comte-1", "photo.comte-2", "photo.comte-3", "photo.gouda-1",
        ])
    }

    // MARK: Settings → Starter cheeses

    private func missing(_ content: StarterContent) throws -> [String] {
        try book.snapshot().missingStarterCheeses(of: content).map(\.name)
    }

    @Test func aBookNeverSeededLacksEveryStarterCheeseInNameOrder() throws {
        let content = try StarterContent(set: .bundled(), photos: .none)
        let names = try missing(content)
        #expect(names.count == 40)
        #expect(names.prefix(3) == ["Brie de Meaux", "Brillat-Savarin", "Brunost"])
        // Folded for its place, so that the É of Époisses does not put it last.
        #expect(names.firstIndex(of: "Époisses") == names.firstIndex(of: "Emmental").map { $0 + 1 })
        #expect(names.last == "Tomme de Savoie")
    }

    @Test func aSeededBookLacksNoStarterCheese() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        #expect(try missing(content) == [])
    }

    @Test func aStarterCheeseInDeletedOrDeletedPermanentlyIsMissingAndOneSetAsideIsNot() throws {
        let content = try StarterFixture.content(upTo: 2)
        try book.seed(content)
        try book.delete(try page("Comté"))
        let gouda = try page("Gouda")
        try book.delete(gouda)
        try book.deletePermanently(gouda)
        #expect(try missing(content) == ["Comté", "Gouda"])

        testBook.setAside(try starter("cheese.comte"))
        testBook.setAside(try starter("cheese.chevre"))
        #expect(try missing(content) == ["Gouda"])
    }

    @Test func aFoldedCopyDoesNotMakeItsCheeseMissing() throws {
        let content = try StarterFixture.content()
        try book.seed(content, at: moment(100))
        let copy = try testBook.starterCheese("cheese.comte", created: 200)
        copy.mergedIntoIdentifier = try page("Comté").recordIdentifier
        #expect(try missing(content) == [])
    }

    @Test func aStarterCheeseInDeletedIsRestoredAsItWas() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        let comte = try page("Comté")
        let tasting = try book.addTasting(to: comte)
        try book.delete(comte, at: moment(500))
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        try book.restoreStarterCheeses(lacking, from: content, at: moment(600))

        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses.map(\.name) == ["Chèvre", "Comté"])
        #expect(snapshot.cheeses.contains { $0 === comte })
        #expect(snapshot.tastings(of: comte) == [tasting])
        #expect(try count(Cheese.self) == 2)
        #expect(try count(Photo.self) == 2)
        #expect(try testBook.removals() == ["remove starter:cheese.comte", "restore starter:cheese.comte"])
    }

    @Test func aStarterCheeseDeletedPermanentlyIsSeededAgainWithoutWhatWasRemovedFromIt() throws {
        let content = try StarterFixture.content()
        try book.seed(content, at: moment(100))
        let comte = try page("Comté")
        let snapshot = try book.snapshot()
        let first = try #require(snapshot.gallery(of: comte).first { $0.starterKey == "photo.comte-1" })
        try book.delete(first, at: moment(200))
        let jura = try #require(snapshot.values(tickedOn: comte).first { $0.starterKey == "region.jura" })
        try book.untick(jura, on: comte, at: moment(200))
        try book.delete(comte, at: moment(300))
        try book.deletePermanently(comte)
        try book.save()

        try book.restoreStarterCheeses(try book.snapshot().missingStarterCheeses(of: content), from: content, at: moment(400))

        #expect(try pages() == ["Chèvre", "Comté"])
        let again = try page("Comté")
        #expect(again !== comte)
        #expect(again.createdDate == moment(400))
        #expect(again.about == "Cooked and pressed.")
        #expect(try gallery(of: "Comté") == ["photo.comte-2"])
        #expect(try defaultPhoto(of: again)?.starterKey == "photo.comte-2")
        #expect(try ticks(on: "Comté") == ["Cow"])
        #expect(again.attributeValues?.compactMap(\.starterKey) == ["milk.cow"])
        // The values the book already has are used; none is made a second time.
        #expect(try count(AttributeValue.self) == 3)
        #expect(try count(Photo.self) == 1)
        #expect(try receipts() == [1])
        #expect(try missing(content) == [])
    }

    @Test func aStarterCheeseThatWasNeverSeededIsSeededWithoutARestore() throws {
        let content = try StarterFixture.content()
        testBook.insert(StarterReceipt(starterVersion: 1))
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        try book.restoreStarterCheeses(lacking.filter { $0.name == "Comté" }, from: content)

        #expect(try pages() == ["Comté"])
        #expect(try ticks(on: "Comté") == ["Cow", "Jura, France"])
        #expect(try testBook.removals() == [])
    }

    /// The book was never seeded, so nothing says its starter cheeses are in it. Were
    /// one cheese restored alone, the seeding after the first import from iCloud would
    /// add it a second time.
    @Test func restoringACheeseOfAVersionNeverSeededSeedsThatVersionWithItsReceipt() throws {
        let content = try StarterFixture.content()
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        try book.restoreStarterCheeses(lacking.filter { $0.name == "Comté" }, from: content)

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try receipts() == [1])
        #expect(try testBook.removals() == [])
        #expect(try book.seed(content) == false)
        #expect(try count(Cheese.self) == 2)
        #expect(try count(AttributeValue.self) == 3)
        #expect(try count(Photo.self) == 2)
    }

    /// Gouda, of version 2, is ticked with Cow, a value of version 1. Were version 2
    /// seeded alone, Gouda would bring Cow with it, and the seeding of version 1 that
    /// follows would make Cow a second time.
    @Test func restoringACheeseOfALaterVersionInABookNeverSeededSeedsEveryVersionUpToIt() throws {
        let content = try StarterFixture.content(upTo: 3)
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        try book.restoreStarterCheeses(lacking.filter { $0.name == "Gouda" }, from: content)

        #expect(try receipts() == [1, 2])
        #expect(try pages() == ["Chèvre", "Comté", "Gouda"])
        #expect(try book.seed(content))
        #expect(try receipts() == [1, 2, 3])
        #expect(try count(Cheese.self) == 3)
        #expect(try count(AttributeValue.self) == 4)
        let milk = try testBook.kind("milk")
        #expect(try book.snapshot().values(ofKind: milk).map(\.name) == ["Cow", "Goat"])
    }

    @Test func restoringACheeseOfALaterVersionSeedsNoVersionAfterIt() throws {
        try book.seed(try StarterFixture.content())
        let content = try StarterFixture.content(upTo: 3)
        #expect(try missing(content) == ["Gouda"])

        try book.restoreStarterCheeses(
            try book.snapshot().missingStarterCheeses(of: content),
            from: content
        )

        #expect(try pages() == ["Chèvre", "Comté", "Gouda"])
        #expect(try receipts() == [1, 2])
        // What else version 2 brought came with it; version 3 is still to seed.
        #expect(try gallery(of: "Chèvre") == ["photo.chevre-1"])
        #expect(try gallery(of: "Comté") == ["photo.comte-1", "photo.comte-2"])
        #expect(try book.seed(content))
        #expect(try receipts() == [1, 2, 3])
        #expect(try count(Cheese.self) == 3)
    }

    /// Seeding skipped the cheese because it was removed, and the restore makes it once.
    @Test func aRemovedCheeseOfAVersionNeverSeededIsRestoredOnce() throws {
        remove(try starter("cheese.comte"))
        let content = try StarterFixture.content()
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        try book.restoreStarterCheeses(lacking, from: content, at: moment(100))

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try count(Cheese.self) == 2)
        #expect(try receipts() == [1])
    }

    @Test func aCheeseNamedTwiceIsRestoredOnce() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        let comte = try page("Comté")
        try book.delete(comte, at: moment(300))
        try book.deletePermanently(comte)
        let lacking = try book.snapshot().missingStarterCheeses(of: content)
        #expect(lacking.map(\.name) == ["Comté"])

        try book.restoreStarterCheeses(lacking + lacking, from: content, at: moment(400))

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try count(Cheese.self) == 2)
        #expect(try count(Photo.self) == 2)
    }

    /// The removals are read once, before the call, so the second naming must not be
    /// answered as if the first had not been.
    @Test func aCheeseInDeletedNamedTwiceIsRestoredByOneRecord() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        try book.delete(try page("Comté"), at: moment(300))
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        try book.restoreStarterCheeses(lacking + lacking, from: content, at: moment(400))

        #expect(try testBook.datedRemovals() == [
            "remove starter:cheese.comte @300.0", "restore starter:cheese.comte @400.0",
        ])
    }

    /// The version seeded on the way is taken back with the rest.
    @Test func aRestoreThatFailsLeavesNoVersionItSeededOnTheWay() throws {
        try book.seed(try StarterFixture.content())
        let comte = try page("Comté")
        try book.delete(comte, at: moment(300))
        try book.deletePermanently(comte)
        try book.save()
        let content = try contentWithUnreadable("comte-1.jpg", upTo: 2)

        #expect(throws: UnreadableFile(file: "comte-1.jpg")) {
            try book.restoreStarterCheeses(
                try book.snapshot().missingStarterCheeses(of: content),
                from: content
            )
        }

        #expect(try pages() == ["Chèvre"])
        #expect(try receipts() == [1])
        #expect(try gallery(of: "Chèvre") == [])
        try book.save()
        #expect(try testBook.saved(Cheese.self).count == 1)
        #expect(try testBook.saved(Photo.self).isEmpty)
        #expect(try testBook.saved(StarterReceipt.self).count == 1)
    }

    @Test func aCopyThatHasNotArrivedDoesNotStandInForItsCheese() throws {
        let content = try StarterFixture.content()
        testBook.insert(StarterReceipt(starterVersion: 1))
        testBook.insert(
            try Cheese(
                starterKey: try StarterKey("cheese.comte"),
                name: "Comté",
                recordIdentifier: UnsetValue.identifier
            )
        )
        let lacking = try book.snapshot().missingStarterCheeses(of: content)
        #expect(lacking.map(\.name) == ["Chèvre", "Comté"])

        try book.restoreStarterCheeses(lacking, from: content)
        #expect(try pages() == ["Chèvre", "Comté"])
    }

    @Test func aStarterCheeseSetAsideIsNotRestored() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        let comte = try page("Comté")
        try book.delete(comte)
        try book.deletePermanently(comte)
        let lacking = try book.snapshot().missingStarterCheeses(of: content)
        testBook.setAside(try starter("cheese.comte"))
        try book.save()

        try book.restoreStarterCheeses(lacking, from: content)

        #expect(!book.hasUnsavedChanges)
        #expect(try pages() == ["Chèvre"])
        #expect(try count(Cheese.self) == 1)
    }

    @Test func restoringACheeseThatIsInTheBookChangesNothing() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        try book.save()

        try book.restoreStarterCheeses(content.set.cheeses, from: content)

        #expect(!book.hasUnsavedChanges)
        #expect(try count(Cheese.self) == 2)
    }

    @Test func aRestoreThatFailsPartWayLeavesNoCheeseAndNoRestoreBehind() throws {
        let content = try StarterFixture.content(upTo: 2)
        try book.seed(content)
        for name in ["Comté", "Gouda"] {
            let cheese = try page(name)
            try book.delete(cheese, at: moment(300))
            try book.deletePermanently(cheese)
        }
        try book.save()
        let lacking = try book.snapshot().missingStarterCheeses(of: content)

        #expect(throws: UnreadableFile(file: "gouda-1.jpg")) {
            try book.restoreStarterCheeses(lacking, from: try contentWithUnreadable("gouda-1.jpg", upTo: 2))
        }

        #expect(try pages() == ["Chèvre"])
        #expect(try count(Cheese.self) == 1)
        // Both made at one moment, so in no order of their own.
        #expect(try testBook.removals().sorted() == ["remove starter:cheese.comte", "remove starter:cheese.gouda"])
        try book.save()
        #expect(try testBook.saved(Cheese.self).count == 1)
        #expect(try testBook.saved(Removal.self).count == 2)
    }

    // MARK: The empty book

    @Test func anEmptyBookNeverSeededIsGivenTheStarterCheesesWithTheirReceipt() throws {
        let content = try StarterFixture.content()
        #expect(try book.snapshot().cheeses.isEmpty)
        #expect(try missing(content) == ["Chèvre", "Comté"])

        try book.addStarterCheeses(from: content)

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try receipts() == [1])
        #expect(try missing(content) == [])
        // The seeding that follows the first import finds the receipt and adds nothing.
        #expect(try book.seed(content) == false)
        #expect(try count(Cheese.self) == 2)
    }

    @Test func aBookEmptiedByTheReaderIsGivenEveryStarterCheeseBack() throws {
        let content = try StarterFixture.content()
        try book.seed(content)
        let comte = try page("Comté")
        try book.delete(comte)
        try book.deletePermanently(comte)
        try book.delete(try page("Chèvre"))
        #expect(try book.snapshot().cheeses.isEmpty)

        try book.addStarterCheeses(from: content)

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try count(Cheese.self) == 2)
        #expect(try receipts() == [1])
    }

    @Test func addingTheStarterCheesesBringsBackWhatSeedingSkipped() throws {
        remove(try starter("cheese.comte"))
        let content = try StarterFixture.content()

        try book.addStarterCheeses(from: content, at: moment(100))

        #expect(try pages() == ["Chèvre", "Comté"])
        #expect(try testBook.removals() == ["remove starter:cheese.comte", "restore starter:cheese.comte"])
    }
}
