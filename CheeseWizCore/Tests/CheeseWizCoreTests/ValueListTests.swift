import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// What the picker, the tags field and Settings → Lists ask of the values: looking one up
/// by a typed name without making it, narrowing a list, merging two by hand, and a
/// region's place.
struct ValueListTests {
    let testBook: TestBook
    let book: Book
    let tag: AttributeKind
    let milk: AttributeKind

    init() throws {
        testBook = try TestBook()
        book = testBook.book
        tag = try testBook.kind("tag")
        milk = try testBook.kind("milk")
    }

    private func addTags(_ names: String...) throws -> [AttributeValue] {
        try names.map { try book.value(ofKind: tag, named: $0) }
    }

    // MARK: Looking a name up

    @Test func aTypedNameFindsTheValueInTheBookAndMakesNone() throws {
        let holiday = try addTags("Holiday board")[0]
        try testBook.context.save()

        let snapshot = try book.snapshot()
        #expect(snapshot.value(ofKind: tag, named: "  holiday BOARD ") === holiday)
        #expect(snapshot.value(ofKind: tag, named: "holiday") == nil)
        #expect(snapshot.value(ofKind: tag, named: "holiday boards") == nil)
        #expect(!book.hasUnsavedChanges)
        #expect(try testBook.saved(AttributeValue.self).count == 1)
    }

    @Test(arguments: ["", "   ", "\n", "\u{200B}"])
    func aNameThatShowsNothingNamesNoValue(name: String) throws {
        _ = try addTags("Holiday")
        #expect(try book.snapshot().value(ofKind: tag, named: name) == nil)
    }

    @Test func aNameIsLookedUpAmongTheValuesOfItsOwnKind() throws {
        let goat = try book.value(ofKind: milk, named: "Goat")
        let snapshot = try book.snapshot()
        #expect(snapshot.value(ofKind: milk, named: "goat") === goat)
        #expect(snapshot.value(ofKind: tag, named: "goat") == nil)
    }

    /// Whatever order the store gives the three in, the reading names the value that
    /// committing the name would tick.
    @Test func ofTwoValuesWithOneNameTheReadingGivesTheOneTheBookWouldTick() throws {
        testBook.insert(AttributeValue(kindKey: "milk", name: "COW", createdDate: moment(2)))
        let first = testBook.insert(
            AttributeValue(kindKey: "milk", name: "cow", createdDate: moment(1))
        )
        testBook.insert(AttributeValue(kindKey: "milk", name: "Cow", createdDate: moment(3)))

        #expect(try book.snapshot().value(ofKind: milk, named: "Cow") === first)
        #expect(try book.value(ofKind: milk, named: "Cow") === first)
    }

    @Test func aDeletedValueAndAFoldedCopyAreNotFoundByTheirNames() throws {
        let tags = try addTags("Gift", "Present", "Old")
        try book.merge(tags[0], into: tags[1])
        try book.delete(tags[2])

        let snapshot = try book.snapshot()
        #expect(snapshot.value(ofKind: tag, named: "gift") == nil)
        #expect(snapshot.value(ofKind: tag, named: "old") == nil)
        #expect(snapshot.value(ofKind: tag, named: "present") === tags[1])
    }

    /// What the picker's Add row asks before it offers to add what was typed.
    @Test(arguments: [
        "Holiday", " holiday\tboard ", "é", "!", "", "   ", "\n", "\u{200B}", "\u{0301}", "\u{0000}",
    ])
    func aNameIsSaidToHaveAProblemExactlyWhenAddingItWouldBeRefused(typed: String) throws {
        let problem = try book.snapshot().problem(withName: typed)
        do {
            _ = try book.value(ofKind: tag, named: typed)
            #expect(problem == nil)
        } catch let refusal as BookError {
            #expect(problem == refusal)
            #expect(refusal == .emptyName)
        }
    }

    // MARK: Narrowing a list

    @Test func typedTextNarrowsAKindsValuesToThoseWhoseNamesHoldIt() throws {
        _ = try addTags("Holiday board", "Gift idea", "holiday", "Fête", "Cheese board")
        _ = try book.value(ofKind: milk, named: "Holiday milk")
        let snapshot = try book.snapshot()
        func names(_ typed: String) -> [String] {
            snapshot.values(ofKind: tag, matching: typed).map(\.name)
        }

        #expect(names("HOLI") == ["holiday", "Holiday board"])
        #expect(names("board") == ["Cheese board", "Holiday board"])
        #expect(names(" fete ") == ["Fête"])
        #expect(names("é") == ["Cheese board", "Fête", "Gift idea"])
        #expect(names("y b") == ["Holiday board"])
        #expect(names("zzz") == [])
    }

    @Test(arguments: ["", "  ", "\n"])
    func textThatShowsNothingNarrowsNothing(typed: String) throws {
        _ = try addTags("Holiday board", "Gift idea", "favorite")
        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: tag, matching: typed) == snapshot.values(ofKind: tag))
        #expect(snapshot.values(ofKind: tag).map(\.name) == ["favorite", "Gift idea", "Holiday board"])
    }

    /// What is typed to narrow the list is read as a name is, so the text that would
    /// name a value also finds it.
    @Test(arguments: [
        "holiday\nboard", "holiday\tboard", "holiday\r\nboard", "holiday\u{0000}board",
        "holiday\u{001F}board", "holiday\u{0085}board", "holiday\u{2028}board", "HOLIDAY  BOARD",
    ])
    func aNameTypedWithABreakInItNarrowsToTheValueItNames(typed: String) throws {
        let board = try addTags("Holiday board", "Gift idea")[0]
        let snapshot = try book.snapshot()
        #expect(snapshot.value(ofKind: tag, named: typed) === board)
        #expect(snapshot.values(ofKind: tag, matching: typed) == [board])
    }

    @Test(arguments: ["\u{200B}", "\u{0301}", "\u{0000}", "\u{2800}"])
    func textThatCouldNameNoValueNarrowsNothing(typed: String) throws {
        _ = try addTags("Holiday board", "Gift idea")
        let snapshot = try book.snapshot()
        #expect(snapshot.value(ofKind: tag, named: typed) == nil)
        #expect(snapshot.values(ofKind: tag, matching: typed) == snapshot.values(ofKind: tag))
    }

    @Test func narrowingLeavesOutWhatTheBookDoesNotShow() throws {
        let tags = try addTags("Gift", "Gift idea", "Gift wrap")
        try book.merge(tags[1], into: tags[0])
        try book.delete(tags[2])
        #expect(try book.snapshot().values(ofKind: tag, matching: "gift") == [tags[0]])
    }

    // MARK: Merging by hand

    @Test func theKeptValueShowsOnEveryCheeseThatEitherWasTickedOn() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        let gift = try testBook.addValue(kindKey: "tag", named: "Gift", tickedOn: comte)
        let present = try testBook.addValue(kindKey: "tag", named: "Present", tickedOn: brie)

        try book.merge(gift, into: present)

        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: tag) == [present])
        #expect(snapshot.values(tickedOn: comte) == [present])
        #expect(snapshot.cheeses(tickedWith: present) == [brie, comte])
        // Nothing is moved: the merged value keeps its tick and its name.
        #expect(comte.attributeValues?.contains { $0 === gift } == true)
        #expect(gift.name == "Gift")
        #expect(present.mergedIntoIdentifier == nil)
    }

    /// The pass would keep the one created first; the reader's choice is another matter.
    @Test func theValueTheReaderKeepsIsTheKeeperWhicheverWasCreatedFirst() throws {
        let older = testBook.insert(AttributeValue(kindKey: "tag", name: "Gift", createdDate: moment(1)))
        let newer = testBook.insert(AttributeValue(kindKey: "tag", name: "Present", createdDate: moment(2)))
        try book.merge(older, into: newer)
        #expect(try book.snapshot().values(ofKind: tag) == [newer])
    }

    @Test func mergingCopiesMergesTheValuesTheyAreFoldedInto() throws {
        let tags = try addTags("Gift", "Gifts", "Present", "Presents")
        try book.merge(tags[1], into: tags[0])
        try book.merge(tags[3], into: tags[2])

        try book.merge(tags[1], into: tags[3])

        #expect(tags[0].mergedIntoIdentifier == tags[2].recordIdentifier)
        #expect(tags[2].mergedIntoIdentifier == nil)
        let cheese = book.addCheese()
        try book.tick(tags[1], on: cheese)
        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: tag) == [tags[2]])
        #expect(snapshot.values(tickedOn: cheese) == [tags[2]])
    }

    @Test func mergingAValueWithItselfOrWithItsOwnCopyChangesNothing() throws {
        let tags = try addTags("Gift", "Gifts")
        try book.merge(tags[1], into: tags[0])
        try testBook.context.save()

        try book.merge(tags[0], into: tags[0])
        try book.merge(tags[0], into: tags[1])
        try book.merge(tags[1], into: tags[0])

        #expect(!book.hasUnsavedChanges)
        #expect(tags[0].mergedIntoIdentifier == nil)
        #expect(try book.snapshot().values(ofKind: tag) == [tags[0]])
    }

    @Test func valuesOfTwoKindsAreNotMerged() throws {
        let goatTag = try addTags("Goat")[0]
        let goat = try book.value(ofKind: milk, named: "Goat")
        #expect(throws: BookError.notOfOneKind) { try book.merge(goatTag, into: goat) }
        #expect(goatTag.mergedIntoIdentifier == nil)
    }

    @Test func aDeletedValueIsNeitherMergedNorMergedInto() throws {
        let tags = try addTags("Gift", "Present")
        try book.delete(tags[0])
        #expect(throws: BookError.notInBook(.removed)) { try book.merge(tags[0], into: tags[1]) }
        #expect(throws: BookError.notInBook(.removed)) { try book.merge(tags[1], into: tags[0]) }
        #expect(tags.map(\.mergedIntoIdentifier) == [nil, nil])
    }

    @Test func untickingTheKeptValueTakesOffTheMergedValuesTick() throws {
        let comte = book.addCheese(named: "Comté")
        let gift = try testBook.addValue(kindKey: "tag", named: "Gift", tickedOn: comte)
        let present = try addTags("Present")[0]
        try book.merge(gift, into: present)

        try book.untick(present, on: comte)

        #expect(try book.snapshot().values(tickedOn: comte) == [])
        #expect(comte.attributeValues == [])
    }

    /// Two devices can each merge the pair the other way round. Both then read the one
    /// created first as the keeper.
    @Test func mergedInBothDirectionsTheValueCreatedFirstIsKept() throws {
        let older = testBook.insert(AttributeValue(kindKey: "tag", name: "Gift", createdDate: moment(1)))
        let newer = testBook.insert(AttributeValue(kindKey: "tag", name: "Present", createdDate: moment(2)))
        try book.merge(older, into: newer)
        older.mergedIntoIdentifier = newer.recordIdentifier
        newer.mergedIntoIdentifier = older.recordIdentifier

        #expect(try book.snapshot().values(ofKind: tag) == [older])
    }

    @Test func aRenameThatIsRefusedNamesTheValueToMergeWith() throws {
        let comte = book.addCheese(named: "Comté")
        let gift = try testBook.addValue(kindKey: "tag", named: "Gift", tickedOn: comte)
        let present = try addTags("Present")[0]

        guard case .refused(let other) = try book.rename(gift, to: "present") else {
            Issue.record("the rename was not refused")
            return
        }
        try book.merge(gift, into: other)

        #expect(other === present)
        #expect(try book.snapshot().values(tickedOn: comte) == [present])
    }

    // MARK: A region's place

    @Test func aRegionsPlaceIsSetAndTakenAway() throws {
        let jura = try book.value(ofKind: testBook.kind("region"), named: "Jura")
        #expect(jura.place == nil)

        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000)
        try book.setPlace(place, of: jura)
        #expect(jura.place == place)
        #expect([jura.latitude, jura.longitude, jura.spanMeters] == [46.7, 5.9, 120_000])

        try book.setPlace(nil, of: jura)
        #expect(jura.place == nil)
        #expect([jura.latitude, jura.longitude, jura.spanMeters] == [nil, nil, nil])
    }

    /// A place that it has already stays.
    @Test func aRegionWithoutAPlaceTakesThatOfTheOneMergedIntoIt() throws {
        let region = try testBook.kind("region")
        let alps = try RegionPlace(latitude: 46, longitude: 7, spanMeters: 300_000)
        let jura = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 90_000)
        let kept = try book.value(ofKind: region, named: "Franche-Comté")
        let pinned = try book.value(ofKind: region, named: "Jura")
        try book.setPlace(jura, of: pinned)
        try book.merge(pinned, into: kept)
        #expect(kept.place == jura)

        let other = try book.value(ofKind: region, named: "Alps")
        try book.setPlace(alps, of: other)
        try book.merge(other, into: kept)
        #expect(kept.place == jura)
    }

    @Test func aValueWithoutAllThreeOfItsNumbersHasNoPlace() throws {
        let jura = try book.value(ofKind: testBook.kind("region"), named: "Jura")
        jura.latitude = 46.7
        jura.longitude = 5.9
        #expect(jura.place == nil)
        jura.spanMeters = 120_000
        #expect(try jura.place == RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000))
    }

    @Test func aPlaceGivenToAFoldedCopyIsKeptOnTheValueTheBookShows() throws {
        let region = try testBook.kind("region")
        let jura = try book.value(ofKind: region, named: "Jura")
        let copy = try book.value(ofKind: region, named: "Jura mountains")
        try book.merge(copy, into: jura)

        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000)
        try book.setPlace(place, of: copy)

        #expect(jura.place == place)
        #expect(copy.place == nil)
    }

    @Test func onlyAValueOfAKindTheMapLooksUpTakesAPlace() throws {
        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000)
        // The last is of a kind only a later version of the app knows.
        let rind = testBook.insert(AttributeValue(kindKey: "rind", name: "Washed"))
        for value in [try book.value(ofKind: milk, named: "Yak"), try addTags("Holiday")[0], rind] {
            #expect(throws: BookError.kindHasNoPlaces) { try book.setPlace(place, of: value) }
            #expect(throws: BookError.kindHasNoPlaces) { try book.setPlace(nil, of: value) }
            #expect(value.place == nil)
            #expect([value.latitude, value.longitude, value.spanMeters] == [nil, nil, nil])
        }
    }

    @Test(arguments: [
        [90, 180, 1], [-90, -180, 40_075_017], [0, 0, Double.leastNonzeroMagnitude],
    ])
    func aPlaceAtTheEdgeOfWhatAMapShowsIsMade(numbers: [Double]) throws {
        let place = try RegionPlace(latitude: numbers[0], longitude: numbers[1], spanMeters: numbers[2])
        #expect([place.latitude, place.longitude, place.spanMeters] == numbers)
    }

    @Test(arguments: [
        [(90.0).nextUp, 0, 1000], [(-90.0).nextDown, 0, 1000],
        [0, (180.0).nextUp, 1000], [0, (-180.0).nextDown, 1000],
        [0, 0, 0], [0, 0, -1], [0, 0, (40_075_017.0).nextUp],
        [.nan, 0, 1000], [0, .nan, 1000], [0, 0, .nan], [0, 0, .infinity], [.infinity, 0, 1000],
    ])
    func aPlaceNoMapCanShowIsNotMade(numbers: [Double]) {
        #expect(throws: BookError.placeOutOfRange) {
            try RegionPlace(latitude: numbers[0], longitude: numbers[1], spanMeters: numbers[2])
        }
    }

    /// Another version of the app, or a hand on the store, can leave numbers that are
    /// no place; the value then reads as having none.
    @Test func numbersInTheStoreThatAreNoPlaceReadAsNone() throws {
        let jura = try book.value(ofKind: testBook.kind("region"), named: "Jura")
        jura.latitude = 46.7
        jura.longitude = 5.9
        jura.spanMeters = -1
        #expect(jura.place == nil)
        jura.spanMeters = 120_000
        jura.longitude = 900
        #expect(jura.place == nil)
    }

    @Test func aDeletedRegionTakesNoPlace() throws {
        let jura = try book.value(ofKind: testBook.kind("region"), named: "Jura")
        try book.delete(jura)
        #expect(throws: BookError.notInBook(.removed)) {
            try book.setPlace(try RegionPlace(latitude: 1, longitude: 2, spanMeters: 3), of: jura)
        }
        #expect(jura.place == nil)
    }
}
