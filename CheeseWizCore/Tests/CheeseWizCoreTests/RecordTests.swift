import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// What the models keep true about their own values.
struct RecordTests {
    private let earlier = Date(timeIntervalSinceReferenceDate: 1_000)
    private let later = Date(timeIntervalSinceReferenceDate: 2_000)

    // MARK: Identifier and created date

    @Test func aNewRecordHasAnIdentifierOfItsOwnAndTheDateItWasMade() {
        let first = Cheese(name: "Comté", createdDate: earlier)
        let second = Cheese(name: "Comté", createdDate: earlier)
        #expect(first.recordIdentifier != second.recordIdentifier)
        #expect(first.recordIdentifier != UnsetValue.identifier)
        #expect(first.createdDate == earlier)
    }

    @Test func identifierAndCreatedDateAreReadBackAsTheyWereSaved() throws {
        let book = try TestBook()
        let identifier = UUID()
        book.context.insert(
            Cheese(name: "Comté", recordIdentifier: identifier, createdDate: earlier)
        )
        try book.context.save()

        let saved = try #require(try book.saved(Cheese.self).first)
        #expect(saved.recordIdentifier == identifier)
        #expect(saved.createdDate == earlier)
    }

    // MARK: Cheese

    @Test func aCheesesFoldedNameFollowsItsName() {
        let cheese = Cheese(name: "Époisses", createdDate: earlier)
        #expect(cheese.foldedName == "epoisses")
        cheese.rename(to: "Brie de Meaux", at: later)
        #expect(cheese.name == "Brie de Meaux")
        #expect(cheese.foldedName == "brie de meaux")
    }

    @Test func renamingOrDescribingACheeseMarksItModified() {
        let cheese = Cheese(name: "Comté", createdDate: earlier)
        #expect(cheese.modifiedDate == earlier)
        cheese.rename(to: "Comté AOP", at: later)
        #expect(cheese.modifiedDate == later)

        let other = Cheese(name: "Gouda", createdDate: earlier)
        other.changeAbout(to: "Waxed, from Holland.", at: later)
        #expect(other.about == "Waxed, from Holland.")
        #expect(other.modifiedDate == later)
    }

    @Test func settingACheeseToWhatItAlreadySaysIsNotAnEdit() {
        let cheese = Cheese(name: "Comté", about: "Nutty.", createdDate: earlier)
        cheese.rename(to: "Comté", at: later)
        cheese.changeAbout(to: "Nutty.", at: later)
        #expect(cheese.modifiedDate == earlier)
    }

    // MARK: Attribute value

    @Test func anAttributeValuesFoldedNameFollowsItsName() {
        let value = AttributeValue(kindKey: "tag", name: " Holiday  Board ")
        #expect(value.foldedName == "holiday board")
        value.rename(to: "Fête")
        #expect(value.name == "Fête")
        #expect(value.foldedName == "fete")
    }

    // MARK: Recipe

    @Test func aRecipeKeepsItsKind() throws {
        let book = try TestBook()
        book.context.insert(Recipe(name: "Fondue", kind: .dish))
        book.context.insert(Recipe(name: "Farmhouse cheddar", kind: .make))
        try book.context.save()

        let kinds = try book.saved(Recipe.self).map { ($0.name, $0.kind) }
        #expect(
            Dictionary(uniqueKeysWithValues: kinds)
                == ["Fondue": .dish, "Farmhouse cheddar": .make]
        )
    }

    @Test func changingARecipeMarksItModified() {
        var dates: [Date] = []
        let stamps = (1...4).map { Date(timeIntervalSinceReferenceDate: 2_000 + Double($0)) }
        let recipe = Recipe(name: "Fondue", kind: .dish, createdDate: earlier)
        recipe.rename(to: "Fondue moitié-moitié", at: stamps[0])
        dates.append(recipe.modifiedDate)
        recipe.changeKind(to: .make, at: stamps[1])
        dates.append(recipe.modifiedDate)
        recipe.changeIngredients(to: "Gruyère, Vacherin", at: stamps[2])
        dates.append(recipe.modifiedDate)
        recipe.changeSteps(to: "Melt slowly.", at: stamps[3])
        dates.append(recipe.modifiedDate)

        #expect(dates == stamps)
        #expect(recipe.name == "Fondue moitié-moitié")
        #expect(recipe.kind == .make)
        #expect(recipe.ingredients == "Gruyère, Vacherin")
        #expect(recipe.steps == "Melt slowly.")
    }

    @Test func settingARecipeToWhatItAlreadySaysIsNotAnEdit() {
        let recipe = Recipe(name: "Fondue", kind: .dish, createdDate: earlier)
        recipe.rename(to: "Fondue", at: later)
        recipe.changeKind(to: .dish, at: later)
        recipe.changeIngredients(to: "", at: later)
        recipe.changeSteps(to: "", at: later)
        #expect(recipe.modifiedDate == earlier)
    }

    // MARK: Ratings

    @Test func aRatingIsReadBackAsItWasSavedAndIsNotThereUntilGiven() throws {
        let book = try TestBook()
        let cheese = book.addCheese()
        let tasting = try book.addTasting(to: cheese)
        let batch = try book.addBatch(to: cheese)
        #expect(tasting.rating == nil)
        #expect(batch.verdictRating == nil)

        tasting.rating = .four
        batch.verdictRating = .two
        try book.context.save()
        #expect(try book.saved(Tasting.self).map(\.rating) == [.four])
        #expect(try book.saved(Batch.self).map(\.verdictRating) == [.two])

        tasting.rating = nil
        try book.context.save()
        #expect(try book.saved(Tasting.self).map(\.rating) == [nil])
    }

    @Test func ratingsRunFromOneStarToFiveInOrder() {
        #expect(StarRating.allCases.map(\.rawValue) == [1, 2, 3, 4, 5])
        #expect(StarRating.allCases.sorted() == StarRating.allCases)
        #expect(StarRating.two < StarRating.five)
    }

    // MARK: Photo owner

    @Test func aPhotoGivenToANewOwnerLeavesItsOldOne() throws {
        let book = try TestBook()
        let folded = book.addCheese(named: "Comté")
        let keeper = book.addCheese(named: "Comté")
        let tasting = try book.addTasting(to: keeper)
        let photo = try book.addPhoto(to: .cheese(folded))
        #expect(folded.photos?.count == 1)

        photo.assign(to: .cheese(keeper))
        #expect(folded.photos?.isEmpty == true)
        #expect(keeper.photos?.map(\.recordIdentifier) == [photo.recordIdentifier])

        photo.assign(to: .tasting(tasting))
        try book.context.save()
        let saved = try #require(try book.saved(Photo.self).first)
        #expect(saved.cheese == nil)
        #expect(saved.recipe == nil)
        #expect(saved.journalEntry == nil)
        #expect(saved.tasting?.recordIdentifier == tasting.recordIdentifier)
        guard case .tasting(let owner) = saved.owner else {
            Issue.record("the photo's owner is not the tasting")
            return
        }
        #expect(owner.recordIdentifier == tasting.recordIdentifier)
    }

    @Test func eachKindOfOwnerHoldsItsPhotos() throws {
        let book = try TestBook()
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        let tasting = try book.addTasting(to: cheese)
        let entry = try book.addJournalEntry(to: try book.addBatch(to: cheese))
        for owner in [
            PhotoOwner.cheese(cheese), .recipe(recipe), .tasting(tasting), .journalEntry(entry),
        ] {
            _ = try book.addPhoto(to: owner)
        }
        try book.context.save()

        #expect(cheese.photos?.count == 1)
        #expect(recipe.photos?.count == 1)
        #expect(tasting.photos?.count == 1)
        #expect(entry.photos?.count == 1)
        #expect(try book.saved(Photo.self).count == 4)
    }

    @Test func aPhotoTakesOneOriginalAndRefusesASecond() throws {
        let book = try TestBook()
        let photo = try book.addPhoto(to: .cheese(book.addCheese()))
        let first = try #require(photo.original)
        let second = PhotoOriginal(imageData: Data([4, 5, 6]))
        book.context.insert(second)

        #expect(throws: PhotoError.alreadyHasOriginal) { try photo.attach(second) }
        #expect(photo.original?.recordIdentifier == first.recordIdentifier)
        #expect(first.photo?.recordIdentifier == photo.recordIdentifier)
    }

    @Test func aPhotoRefusesAnOriginalThatAnotherPhotoHas() throws {
        let book = try TestBook()
        let cheese = book.addCheese()
        let photo = try book.addPhoto(to: .cheese(cheese))
        let original = try #require(photo.original)
        let other = Photo()
        book.context.insert(other)
        other.assign(to: .cheese(cheese))

        #expect(throws: PhotoError.originalBelongsToAnotherPhoto) { try other.attach(original) }
        #expect(other.original == nil)
        #expect(photo.original?.recordIdentifier == original.recordIdentifier)
    }

    // MARK: Default photo

    @Test func aCheesesDefaultPhotoIsReadFromAnywhereInItsGallery() throws {
        let book = try TestBook()
        let cheese = book.addCheese()
        let own = try book.addPhoto(to: .cheese(cheese))
        let ofTasting = try book.addPhoto(to: .tasting(book.addTasting(to: cheese)))
        let entry = try book.addJournalEntry(to: try book.addBatch(to: cheese))
        let ofJournal = try book.addPhoto(to: .journalEntry(entry))
        #expect(try defaultPhoto(of: cheese) == nil)

        for photo in [own, ofTasting, ofJournal] {
            cheese.defaultPhotoIdentifier = photo.recordIdentifier
            try book.context.save()
            let saved = try #require(try book.saved(Cheese.self).first)
            #expect(try defaultPhoto(of: saved)?.recordIdentifier == photo.recordIdentifier)
        }
    }

    @Test func aDefaultThatNamesNoPhotoInTheGalleryReadsAsNone() throws {
        let book = try TestBook()
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        let ofCheese = try book.addPhoto(to: .cheese(cheese))
        let ofRecipe = try book.addPhoto(to: .recipe(recipe))

        // A photo of something else, and a photo that is not in the store.
        cheese.defaultPhotoIdentifier = ofRecipe.recordIdentifier
        #expect(try defaultPhoto(of: cheese) == nil)
        cheese.defaultPhotoIdentifier = UUID()
        #expect(try defaultPhoto(of: cheese) == nil)

        recipe.defaultPhotoIdentifier = ofCheese.recordIdentifier
        #expect(try defaultPhoto(of: recipe) == nil)
        recipe.defaultPhotoIdentifier = ofRecipe.recordIdentifier
        #expect(try defaultPhoto(of: recipe)?.recordIdentifier == ofRecipe.recordIdentifier)
    }

    // MARK: Starter keys

    @Test(arguments: [
        "cheese.comte", "milk.cow", "region.puglia", "cheese.mozzarella-di-bufala-campana",
        "cheese.tomme-2",
    ])
    func aKindADotAndANameIsAStarterKey(text: String) throws {
        #expect(try StarterKey(text).text == text)
    }

    @Test(arguments: [
        "", "cheese", "cheese.", ".comte", "cheese.a.b", "cheese.a b", "Cheese.comte",
        "cheese.Comte", "cheese.comté", "fromage-frais.a",
        // With these two a tick could be read two ways: `cheese.a/b` with `milk.c`, and
        // `cheese.a` with `b/milk.c`.
        "cheese.a/b", "b/milk.c",
    ])
    func anythingElseIsNotAStarterKey(text: String) {
        #expect(throws: StarterKeyError.malformed(text)) { try StarterKey(text) }
    }

    @Test func aStarterRecordKeepsItsKey() throws {
        let comte = try Cheese(starterKey: try StarterKey("cheese.comte"), name: "Comté")
        #expect(comte.starterKey == "cheese.comte")
        #expect(Cheese(name: "Comté").starterKey == nil)
        let cow = try AttributeValue(starterKey: try StarterKey("milk.cow"), name: "Cow")
        #expect(cow.starterKey == "milk.cow")
        #expect(cow.kindKey == "milk")
        let photo = try Photo(starterKey: try StarterKey("photo.comte-1"))
        #expect(photo.starterKey == "photo.comte-1")
    }

    /// A value keyed as a cheese would share its removal with the cheese of that key.
    @Test func aStarterKeyOfTheWrongKindIsRefused() throws {
        let cow = try StarterKey("milk.cow")
        let comte = try StarterKey("cheese.comte")
        let photo = try StarterKey("photo.comte-1")
        #expect(throws: StarterKeyError.wrongKind("milk.cow", expected: "cheese")) {
            try Cheese(starterKey: cow, name: "Cow")
        }
        #expect(throws: StarterKeyError.wrongKind("photo.comte-1", expected: "cheese")) {
            try Cheese(starterKey: photo, name: "Comté")
        }
        #expect(throws: StarterKeyError.wrongKind("cheese.comte", expected: "photo")) {
            try Photo(starterKey: comte)
        }
        #expect(throws: StarterKeyError.notAValueKind("cheese.comte")) {
            try AttributeValue(starterKey: comte, name: "Comté")
        }
        #expect(throws: StarterKeyError.notAValueKind("photo.comte-1")) {
            try AttributeValue(starterKey: photo, name: "Comté")
        }
    }

    // MARK: Removal

    /// These forms are stored and synced, so they are fixed for good.
    @Test func aRemovalTargetIsStoredInOneFixedForm() throws {
        let identifier = try #require(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"))
        let comte = try StarterKey("cheese.comte")
        let cow = try StarterKey("milk.cow")
        #expect(RemovalTarget.starter(comte).storedForm == "starter:cheese.comte")
        #expect(
            RemovalTarget.starterTick(cheese: comte, value: cow).storedForm
                == "tick:cheese.comte/milk.cow"
        )
        #expect(
            RemovalTarget.record(identifier).storedForm
                == "record:E621E1F8-C36C-495A-93FC-0C247A3E6E5F"
        )
    }

    @Test func differentRemovalTargetsNeverShareAStoredForm() throws {
        let comte = try StarterKey("cheese.comte")
        let brie = try StarterKey("cheese.brie")
        let cow = try StarterKey("milk.cow")
        let targets: [RemovalTarget] = [
            .starter(comte),
            .starter(cow),
            .starterTick(cheese: comte, value: cow),
            .starterTick(cheese: brie, value: cow),
            .starterTick(cheese: cow, value: comte),
            .record(UUID()),
            .record(UUID()),
        ]
        #expect(Set(targets.map(\.storedForm)).count == targets.count)
    }

    @Test func aRemovalIsReadBackAsItWasSaved() throws {
        let book = try TestBook()
        let target = RemovalTarget.starter(try StarterKey("cheese.comte"))
        book.context.insert(Removal(target: target, action: .remove, createdDate: earlier))
        book.context.insert(Removal(target: target, action: .restore, createdDate: later))
        try book.context.save()

        let saved = try book.saved(Removal.self).sorted { $0.createdDate < $1.createdDate }
        #expect(saved.map(\.target) == [target.storedForm, target.storedForm])
        #expect(saved.map(\.action) == [.remove, .restore])
        #expect(saved.map(\.createdDate) == [earlier, later])
    }

    @Test func aStarterReceiptIsReadBackAsItWasSaved() throws {
        let book = try TestBook()
        book.context.insert(StarterReceipt(starterVersion: 2))
        try book.context.save()
        #expect(try book.saved(StarterReceipt.self).map(\.starterVersion) == [2])
    }

    /// These stand for "not arrived" in every store there will ever be, so they are fixed.
    @Test func theValuesThatMarkARecordAsNotArrivedAreFixed() {
        #expect(UnsetValue.identifier.uuidString == "00000000-0000-0000-0000-000000000000")
        #expect(UnsetValue.date == Date.distantPast)
        #expect(!Cheese(name: "", recordIdentifier: UnsetValue.identifier).hasArrived)
        #expect(!Cheese(name: "", createdDate: UnsetValue.date).hasArrived)
        #expect(Cheese(name: "").hasArrived)
    }
}
