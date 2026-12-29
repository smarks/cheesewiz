import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// Ticking and unticking values and tags, and which ticks a page shows.
struct TickTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    private func value(_ name: String, starterKey: String? = nil) throws -> AttributeValue {
        guard let starterKey else {
            return testBook.insert(AttributeValue(kindKey: "milk", name: name))
        }
        return testBook.insert(try AttributeValue(starterKey: try StarterKey(starterKey), name: name))
    }

    private func copy(of keeper: AttributeValue, starterKey: String? = nil) throws -> AttributeValue {
        let copy = try value(keeper.name, starterKey: starterKey)
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        return copy
    }

    /// Makes the link itself, as a copy of the book arriving from another device has it.
    private func link(_ value: AttributeValue, to cheese: Cheese) {
        cheese.attributeValues = (cheese.attributeValues ?? []) + [value]
    }

    private func comteCow() throws -> RemovalTarget {
        .starterTick(cheese: try StarterKey("cheese.comte"), value: try StarterKey("milk.cow"))
    }

    @Test func aValueTickedTwiceShowsOnce() throws {
        let cheese = book.addCheese()
        let cow = try value("Cow")
        try book.tick(cow, on: cheese)
        try book.tick(cow, on: cheese)
        #expect(cheese.attributeValues?.count == 1)
        #expect(try book.snapshot().values(tickedOn: cheese) == [cow])
        #expect(try book.snapshot().cheeses(tickedWith: cow) == [cheese])
    }

    @Test func aTickOnAFoldedCopyShowsAsItsKeeperOnce() throws {
        let cheese = book.addCheese()
        let keeper = try value("Cow")
        let folded = try copy(of: keeper)
        link(folded, to: cheese)
        link(keeper, to: cheese)

        let snapshot = try book.snapshot()
        #expect(snapshot.values(tickedOn: cheese) == [keeper])
        #expect(snapshot.cheeses(tickedWith: keeper) == [cheese])
        #expect(snapshot.cheeses(tickedWith: folded) == [cheese])
    }

    @Test func aPagesValuesAreInNameOrder() throws {
        let cheese = book.addCheese()
        let typed = ["Sheep", "cow", "Yak", "Goat", "Buffalo", "Ädelost", "camel", "Mare"]
        for name in typed { try book.tick(try value(name), on: cheese) }
        #expect(try book.snapshot().values(tickedOn: cheese).map(\.name) == [
            "Ädelost", "Buffalo", "camel", "cow", "Goat", "Mare", "Sheep", "Yak",
        ])
    }

    /// The keeper is shown with the ticks of every copy folded into it.
    @Test func aValuesPagesAreItsOwnAndItsCopiesInPageOrder() throws {
        let keeper = try value("Cow")
        let folded = try copy(of: keeper)
        let zamorano = book.addCheese(named: "Zamorano")
        let brie = book.addCheese(named: "Brie")
        let comte = book.addCheese(named: "Comté")
        link(keeper, to: zamorano)
        link(folded, to: brie)
        link(folded, to: comte)
        link(keeper, to: comte)
        #expect(try book.snapshot().cheeses(tickedWith: keeper) == [brie, comte, zamorano])
    }

    @Test func tickingAFoldedCopyTicksItsKeeper() throws {
        let cheese = book.addCheese()
        let keeper = try value("Cow")
        let folded = try copy(of: keeper)
        try book.tick(folded, on: cheese)
        #expect(cheese.attributeValues ?? [] == [keeper])
    }

    @Test func aPageThatShowsAValueThroughACopyIsNotTickedAgain() throws {
        let cheese = book.addCheese()
        let keeper = try value("Cow")
        let folded = try copy(of: keeper)
        link(folded, to: cheese)
        try book.tick(keeper, on: cheese)
        #expect(cheese.attributeValues ?? [] == [folded])
    }

    @Test func untickingClearsTheTickOnTheKeeperAndOnEveryCopy() throws {
        let cheese = book.addCheese()
        let goat = try value("Goat")
        let keeper = try value("Cow")
        let first = try copy(of: keeper)
        let second = try copy(of: first)
        for ticked in [goat, keeper, first, second] { link(ticked, to: cheese) }

        try book.untick(first, on: cheese)
        #expect(cheese.attributeValues ?? [] == [goat])
        #expect(try book.snapshot().values(tickedOn: cheese) == [goat])
        #expect(try book.snapshot().cheeses(tickedWith: keeper) == [])
    }

    @Test func theTickOfACopyThatIsItselfRemovedIsNotCounted() throws {
        let cheese = book.addCheese()
        let other = book.addCheese(named: "Brie")
        let keeper = try value("Cow")
        let folded = try copy(of: keeper)
        link(folded, to: cheese)
        link(keeper, to: other)
        testBook.insert(Removal(target: folded.removalTarget, action: .remove))

        let snapshot = try book.snapshot()
        #expect(snapshot.values(tickedOn: cheese) == [])
        #expect(snapshot.cheeses(tickedWith: keeper) == [other])
    }

    @Test func aValueThatIsNotInTheBookCanBeNeitherTickedNorUnticked() throws {
        let cheese = book.addCheese()
        let deleted = try value("Cow")
        let setAside = try value("Goat")
        let notArrived = testBook.insert(
            AttributeValue(kindKey: "milk", name: "Yak", recordIdentifier: UnsetValue.identifier)
        )
        let other = try TestBook()
        let elsewhere = other.insert(AttributeValue(kindKey: "milk", name: "Sheep"))
        for ticked in [deleted, setAside, notArrived] { link(ticked, to: cheese) }
        testBook.insert(Removal(target: deleted.removalTarget, action: .remove))
        testBook.insert(Removal(target: setAside.removalTarget, action: .unknown("archive")))

        let refusals: [(AttributeValue, Absence)] = [
            (deleted, .removed), (setAside, .setAside), (notArrived, .notArrived),
            (elsewhere, .anotherContext),
        ]
        for (ticked, absence) in refusals {
            #expect(throws: BookError.notInBook(absence)) { try book.tick(ticked, on: cheese) }
            #expect(throws: BookError.notInBook(absence)) { try book.untick(ticked, on: cheese) }
        }
        #expect(cheese.attributeValues?.count == 3)
        #expect(try book.snapshot().values(tickedOn: cheese) == [])
    }

    @Test func aValuesPagesLeaveOutDeletedAndFoldedOnes() throws {
        let cow = try value("Cow")
        let standing = book.addCheese(named: "Brie")
        let deleted = book.addCheese(named: "Comté")
        let keeper = try testBook.starterCheese("cheese.gouda")
        let folded = try testBook.starterCheese("cheese.gouda")
        folded.mergedIntoIdentifier = keeper.recordIdentifier
        for cheese in [standing, deleted, folded] { link(cow, to: cheese) }
        testBook.insert(Removal(target: deleted.removalTarget, action: .remove))

        #expect(try book.snapshot().cheeses(tickedWith: cow) == [standing])
    }

    // MARK: Starter ticks

    @Test func untickingAStarterValueOnAStarterCheeseIsRecordedAndTickingItAgainRestoresIt() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        try book.tick(cow, on: comte)
        #expect(try testBook.removals() == [])

        try book.untick(cow, on: comte)
        #expect(try testBook.removals() == ["remove tick:cheese.comte/milk.cow"])
        #expect(try book.snapshot().values(tickedOn: comte) == [])
        // Unticking what is already unticked records nothing more.
        try book.untick(cow, on: comte)
        #expect(try testBook.removals().count == 1)

        try book.tick(cow, on: comte)
        #expect(try testBook.removals() == [
            "remove tick:cheese.comte/milk.cow", "restore tick:cheese.comte/milk.cow",
        ])
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])
    }

    @Test func aRemovedStarterTickDoesNotShowOnAnotherCopyOfTheCheese() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        try book.tick(cow, on: comte)
        try book.untick(cow, on: comte)

        // A second copy of the starter set, seeded on another device, with its tick.
        let secondComte = try testBook.starterCheese()
        let secondCow = try value("Cow", starterKey: "milk.cow")
        link(secondCow, to: secondComte)
        link(cow, to: secondComte)

        let snapshot = try book.snapshot()
        #expect(snapshot.values(tickedOn: secondComte) == [])
        #expect(snapshot.cheeses(tickedWith: cow) == [])
        #expect(snapshot.cheeses(tickedWith: secondCow) == [])
    }

    @Test func aTickIsRecordedOnlyWhenBothTheCheeseAndTheValueAreStarterContent() throws {
        let comte = try testBook.starterCheese()
        let own = book.addCheese(named: "My tomme")
        let cow = try value("Cow", starterKey: "milk.cow")
        let typed = try value("Yak")
        for (ticked, cheese) in [(typed, comte), (cow, own), (typed, own)] {
            try book.tick(ticked, on: cheese)
            try book.untick(ticked, on: cheese)
            #expect(cheese.attributeValues == [])
        }
        #expect(try testBook.removals() == [])
    }

    @Test func untickingATypedKeeperRecordsTheStarterCopiesFoldedIntoIt() throws {
        let comte = try testBook.starterCheese()
        let typed = try value("Cow")
        let seeded = try copy(of: typed, starterKey: "milk.cow")
        _ = try copy(of: typed, starterKey: "milk.cow")
        link(seeded, to: comte)

        try book.untick(typed, on: comte)
        #expect(comte.attributeValues == [])
        #expect(try testBook.removals() == ["remove tick:cheese.comte/milk.cow"])

        // The new tick is made on the keeper, and the record of the unticking is undone.
        try book.tick(seeded, on: comte)
        #expect(comte.attributeValues ?? [] == [typed])
        #expect(try testBook.removals().last == "restore tick:cheese.comte/milk.cow")
        #expect(try book.snapshot().values(tickedOn: comte) == [typed])
    }

    /// The snapshot and `Book` read a starter tick by the same rule: by every starter key
    /// in the value's family, wherever the link itself is.
    @Test func aTickHeldByTheKeeperIsUntickedByARemovalOfItsStarterCopysTick() throws {
        let comte = try testBook.starterCheese()
        let typed = try value("Cow")
        let seeded = try copy(of: typed, starterKey: "milk.cow")
        link(seeded, to: comte)
        try book.untick(typed, on: comte, at: moment(100))
        try book.tick(typed, on: comte, at: moment(200))
        #expect(comte.attributeValues ?? [] == [typed])
        #expect(try book.snapshot().values(tickedOn: comte) == [typed])

        // Another device's unticking, made later, arrives.
        testBook.insert(Removal(target: try comteCow(), action: .remove, createdDate: moment(300)))
        let snapshot = try book.snapshot()
        #expect(snapshot.values(tickedOn: comte) == [])
        #expect(snapshot.cheeses(tickedWith: typed) == [])

        // Ticking it here once more answers that removal, and adds no second link.
        try book.tick(typed, on: comte, at: moment(400))
        #expect(comte.attributeValues ?? [] == [typed])
        #expect(try book.snapshot().values(tickedOn: comte) == [typed])
        #expect(try testBook.removals().last == "restore tick:cheese.comte/milk.cow")
    }

    @Test func untickingAValueThatIsNotTickedRecordsNothing() throws {
        let comte = try testBook.starterCheese()
        let sheep = try value("Sheep", starterKey: "milk.sheep")
        try book.untick(sheep, on: comte)
        #expect(try testBook.removals() == [])
    }

    /// As when a second copy of the starter cheese arrives with the tick in place. The
    /// page does not show the tick, so there is nothing to untick; the pass clears the
    /// link.
    @Test func untickingATickThatARemovalAlreadyHidesChangesNothing() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        link(cow, to: comte)
        testBook.insert(Removal(target: try comteCow(), action: .remove, createdDate: moment(100)))
        try book.untick(cow, on: comte, at: moment(200))
        #expect(comte.attributeValues ?? [] == [cow])
        #expect(try testBook.datedRemovals() == ["remove tick:cheese.comte/milk.cow @100.0"])
    }

    /// Unticking a tick the page does not show would outrank the later version's record
    /// with a removal of this version's own.
    @Test func untickingATickSetAsideByALaterVersionChangesNothing() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        link(cow, to: comte)
        testBook.setAside(try comteCow(), at: moment(100))
        #expect(try book.snapshot().values(tickedOn: comte) == [])
        try book.untick(cow, on: comte, at: moment(200))
        #expect(comte.attributeValues ?? [] == [cow])
        #expect(try testBook.datedRemovals() == ["archive tick:cheese.comte/milk.cow @100.0"])
    }

    /// Two seeded values folded together, as when a starter value was renamed to match
    /// another: the family's tick is recorded under each key.
    @Test func aFamilyWithTwoStarterKeysIsUntickedUnderBothAndHiddenByARemovalOfEither() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let cattle = try copy(of: cow, starterKey: "milk.cattle")
        let other = RemovalTarget.starterTick(
            cheese: try StarterKey("cheese.comte"),
            value: try StarterKey("milk.cattle")
        )
        link(cow, to: comte)
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])

        // A removal that names the copy's key hides the tick the keeper holds.
        testBook.insert(Removal(target: other, action: .remove, createdDate: moment(100)))
        #expect(try book.snapshot().values(tickedOn: comte) == [])
        try book.tick(cattle, on: comte, at: moment(200))
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])

        try book.untick(cow, on: comte, at: moment(300))
        #expect(Set(try testBook.datedRemovals()) == [
            "remove tick:cheese.comte/milk.cattle @100.0", "restore tick:cheese.comte/milk.cattle @200.0",
            "remove tick:cheese.comte/milk.cattle @300.0", "remove tick:cheese.comte/milk.cow @300.0",
        ])
        #expect(try book.snapshot().values(tickedOn: comte) == [])
    }

    // MARK: Merging two values that are ticked

    private func comteGoat() throws -> RemovalTarget {
        .starterTick(cheese: try StarterKey("cheese.comte"), value: try StarterKey("milk.goat"))
    }

    /// One record of an unticking hides the whole merged value on its cheese, so the
    /// merge answers it wherever the other value showed.
    @Test(arguments: [true, false])
    func aMergedValueStillShowsWhereOneOfTheTwoWasUnticked(untickedIsKept: Bool) throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        link(cow, to: comte)
        link(goat, to: comte)
        try book.untick(cow, on: comte, at: moment(100))
        #expect(try book.snapshot().values(tickedOn: comte) == [goat])

        let kept = untickedIsKept ? cow : goat
        try book.merge(untickedIsKept ? goat : cow, into: kept, at: moment(200))

        #expect(try book.snapshot().values(tickedOn: comte) == [kept])
        #expect(try book.snapshot().cheeses(tickedWith: kept) == [comte])
        #expect(try testBook.datedRemovals() == [
            "remove tick:cheese.comte/milk.cow @100.0", "restore tick:cheese.comte/milk.cow @200.0",
        ])
    }

    @Test func aMergeBringsTheValueToNoPageThatShowedNeitherOfTheTwo() throws {
        let comte = try testBook.starterCheese()
        let gouda = try testBook.starterCheese("cheese.gouda", named: "Gouda")
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        // Comté had only Cow, unticked. Gouda had both, each unticked. The links are
        // still there, as another device's copy of each cheese arrives with them, and
        // the records are what hide them.
        link(cow, to: comte)
        for milk in [cow, goat] { link(milk, to: gouda) }
        for (cheese, milk) in [("comte", "cow"), ("gouda", "cow"), ("gouda", "goat")] {
            let target = RemovalTarget.starterTick(
                cheese: try StarterKey("cheese.\(cheese)"),
                value: try StarterKey("milk.\(milk)")
            )
            testBook.insert(Removal(target: target, action: .remove, createdDate: moment(100)))
        }
        // All three made at one moment, so in no order of their own.
        let before = try testBook.removals().sorted()
        #expect(before.count == 3)
        #expect(try book.snapshot().values(tickedOn: gouda) == [])

        try book.merge(cow, into: goat, at: moment(200))

        #expect(try book.snapshot().values(tickedOn: comte) == [])
        #expect(try book.snapshot().values(tickedOn: gouda) == [])
        #expect(try book.snapshot().cheeses(tickedWith: goat) == [])
        #expect(try testBook.removals().sorted() == before)
    }

    /// Two copies of a starter cheese share their tick records, and the removals are
    /// read once, before the merge writes any answer.
    @Test func aMergeAnswersARecordOnceWhenTwoCopiesOfTheCheeseShowTheValue() throws {
        let copies = try [1.0, 2.0].map { try testBook.starterCheese(created: $0) }
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        for copy in copies { link(goat, to: copy) }
        testBook.insert(Removal(target: try comteCow(), action: .remove, createdDate: moment(100)))

        try book.merge(cow, into: goat, at: moment(200))

        #expect(try testBook.datedRemovals() == [
            "remove tick:cheese.comte/milk.cow @100.0", "restore tick:cheese.comte/milk.cow @200.0",
        ])
    }

    /// Another device's copy of the cheese arrives with the tick in place, and the
    /// record of its unticking is what hides it there.
    @Test func aMergeLeavesAnUntickingThatStillHidesTheLinkOfACopy() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        link(cow, to: comte)
        testBook.insert(Removal(target: try comteCow(), action: .remove, createdDate: moment(100)))

        try book.merge(cow, into: goat, at: moment(200))

        #expect(try book.snapshot().values(tickedOn: comte) == [])
        #expect(try testBook.removals() == ["remove tick:cheese.comte/milk.cow"])
    }

    @Test func aMergeAnswersAnUntickingOnAPageInDeleted() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        link(cow, to: comte)
        link(goat, to: comte)
        try book.untick(goat, on: comte, at: moment(100))
        try book.delete(comte, at: moment(150))

        try book.merge(cow, into: goat, at: moment(200))
        try book.restore(comte, at: moment(300))

        #expect(try book.snapshot().values(tickedOn: comte) == [goat])
    }

    /// A page deleted permanently is still listed by its values until the save.
    @Test func aMergeRecordsNothingForAPageThatIsGone() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        link(cow, to: comte)
        link(goat, to: comte)
        try book.untick(cow, on: comte, at: moment(100))
        try book.delete(comte, at: moment(150))
        try book.deletePermanently(comte)
        let before = try testBook.datedRemovals()

        try book.merge(cow, into: goat, at: moment(200))

        #expect(try testBook.datedRemovals() == before)
    }

    /// The merge is no decision about that tick, so the later version's record stands,
    /// and hides the merged value on its cheese as it hid the one.
    @Test func aMergeDoesNotAnswerATickSetAsideByALaterVersion() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let goat = try value("Goat", starterKey: "milk.goat")
        link(cow, to: comte)
        link(goat, to: comte)
        testBook.setAside(try comteGoat(), at: moment(100))
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])

        try book.merge(goat, into: cow, at: moment(200))

        #expect(try book.snapshot().values(tickedOn: comte) == [])
        #expect(try testBook.removals() == ["archive tick:cheese.comte/milk.goat"])
    }

    /// A later version of the app did something to the tick that this one does not know.
    @Test func aTickSetAsideByALaterVersionDoesNotShowUntilItIsTickedHere() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        link(cow, to: comte)
        testBook.insert(
            Removal(target: try comteCow(), action: .unknown("archive"), createdDate: moment(100))
        )
        #expect(try book.snapshot().values(tickedOn: comte) == [])
        #expect(try book.snapshot().cheeses(tickedWith: cow) == [])

        // A decision made here outranks it, even one dated earlier by this device's clock.
        try book.tick(cow, on: comte, at: moment(50))
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])
        #expect(try testBook.removals() == [
            "archive tick:cheese.comte/milk.cow", "restore tick:cheese.comte/milk.cow",
        ])
    }

    @Test func aTickMadeAtTheMomentOfItsUntickingStillShows() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        let moment = Date(timeIntervalSinceReferenceDate: 5_000)
        try book.tick(cow, on: comte, at: moment)
        try book.untick(cow, on: comte, at: moment)
        try book.tick(cow, on: comte, at: moment)
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])
    }

    /// Another device's clock runs a day ahead. What is done here, after its removal has
    /// arrived, still takes effect.
    @Test func aTickAnswersARemovalDatedInTheFuture() throws {
        let comte = try testBook.starterCheese()
        let cow = try value("Cow", starterKey: "milk.cow")
        link(cow, to: comte)
        let now = Date(timeIntervalSinceReferenceDate: 5_000)
        testBook.insert(
            Removal(target: try comteCow(), action: .remove, createdDate: now.addingTimeInterval(86_400))
        )
        #expect(try book.snapshot().values(tickedOn: comte) == [])

        try book.tick(cow, on: comte, at: now)
        #expect(try book.snapshot().values(tickedOn: comte) == [cow])
    }
}
