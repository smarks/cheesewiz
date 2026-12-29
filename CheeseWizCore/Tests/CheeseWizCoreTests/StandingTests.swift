import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// What is in the book: which records stand, which are removed, and which are folded
/// behind a keeper.
struct StandingTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    private func record(_ action: RemovalAction, of target: RemovalTarget, at seconds: TimeInterval) {
        testBook.insert(Removal(target: target, action: action, createdDate: moment(seconds)))
    }

    private func value(
        _ name: String,
        starterKey: String? = nil,
        createdAt seconds: TimeInterval = 0,
        identifier: UUID = UUID()
    ) throws -> AttributeValue {
        guard let starterKey else {
            return testBook.insert(
                AttributeValue(
                    kindKey: "milk",
                    name: name,
                    recordIdentifier: identifier,
                    createdDate: moment(seconds)
                )
            )
        }
        return testBook.insert(
            try AttributeValue(
                starterKey: try StarterKey(starterKey),
                name: name,
                recordIdentifier: identifier,
                createdDate: moment(seconds)
            )
        )
    }

    private func standingMilks() throws -> [AttributeValue] {
        try book.snapshot().values(ofKind: testBook.kind("milk"))
    }

    // MARK: Removals

    @Test func aPageIsOutOfTheBookWhileTheLatestRemovalNamingItIsARemoval() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        #expect(try book.snapshot().cheeses == [brie, comte])

        record(.remove, of: comte.removalTarget, at: 100)
        #expect(try book.snapshot().cheeses == [brie])

        record(.restore, of: comte.removalTarget, at: 300)
        #expect(try book.snapshot().cheeses == [brie, comte])

        // Another device's removal, made before the restore, arrives after it.
        record(.remove, of: comte.removalTarget, at: 200)
        #expect(try book.snapshot().cheeses == [brie, comte])
    }

    @Test func aRecipeIsRemovedAndRestoredTheSameWay() throws {
        let fondue = try book.addRecipe(named: "Fondue", kind: .dish)
        let raclette = try book.addRecipe(named: "Raclette", kind: .dish)
        record(.remove, of: fondue.removalTarget, at: 100)
        #expect(try book.snapshot().recipes == [raclette])
        record(.restore, of: fondue.removalTarget, at: 200)
        #expect(try book.snapshot().recipes == [fondue, raclette])
    }

    @Test(arguments: [[RemovalAction.remove, .restore], [.restore, .remove]])
    func ofARemovalAndARestoreMadeAtOneMomentTheRemovalStands(inOrder actions: [RemovalAction]) throws {
        let comte = book.addCheese()
        for action in actions { record(action, of: comte.removalTarget, at: 100) }
        #expect(try book.snapshot().cheeses == [])
    }

    @Test func aRecordWithAStarterKeyIsNamedByItAndAnyOtherByItsIdentifier() throws {
        let seeded = try Cheese(starterKey: try StarterKey("cheese.comte"), name: "Comté")
        let own = Cheese(name: "My tomme")
        let recipe = Recipe(name: "Fondue", kind: .dish)
        #expect(seeded.removalTarget == .starter(try StarterKey("cheese.comte")))
        #expect(own.removalTarget == .record(own.recordIdentifier))
        #expect(recipe.removalTarget == .record(recipe.recordIdentifier))
        #expect(try value("Cow", starterKey: "milk.cow").removalTarget.storedForm == "starter:milk.cow")
    }

    @Test func aRemovalByStarterKeyCoversEveryCopyAndOneByIdentifierOnlyItsRecord() throws {
        let key = try StarterKey("cheese.comte")
        testBook.insert(try Cheese(starterKey: key, name: "Comté"))
        testBook.insert(try Cheese(starterKey: key, name: "Comté"))
        let own = book.addCheese(named: "Comté")
        let other = book.addCheese(named: "Comté")

        record(.remove, of: .starter(key), at: 100)
        record(.remove, of: own.removalTarget, at: 100)
        #expect(try book.snapshot().cheeses == [other])
    }

    // MARK: Folds

    @Test func aFoldedCopyIsHiddenBehindItsKeeper() throws {
        let keeper = try value("Cow")
        let copy = try value("Cow")
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        #expect(try standingMilks() == [keeper])
    }

    @Test func aChainOfFoldsEndsAtOneKeeper() throws {
        let keeper = try value("Cow")
        let middle = try value("Cow")
        let last = try value("Cow")
        middle.mergedIntoIdentifier = keeper.recordIdentifier
        last.mergedIntoIdentifier = middle.recordIdentifier
        let cheese = book.addCheese()
        cheese.attributeValues = [last]

        #expect(try standingMilks() == [keeper])
        #expect(try book.snapshot().values(tickedOn: cheese) == [keeper])
    }

    /// A removal covers what it names and no more.
    @Test func aCopyStandsAgainWhenItsKeeperIsRemoved() throws {
        let keeper = try value("Cow")
        let copy = try value("Cow")
        let copyOfCopy = try value("Cow")
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        copyOfCopy.mergedIntoIdentifier = copy.recordIdentifier
        record(.remove, of: keeper.removalTarget, at: 100)
        #expect(try standingMilks() == [copy])
    }

    @Test func aCopyStandsUntilItsKeeperArrives() throws {
        let copy = try value("Cow")
        copy.mergedIntoIdentifier = UUID()
        #expect(try standingMilks() == [copy])
    }

    @Test func ofTwoRecordsMergedIntoEachOtherTheOneCreatedFirstIsTheKeeper() throws {
        let first = try value("Cow", createdAt: 100)
        let second = try value("Cow", createdAt: 200)
        let third = try value("Cow", createdAt: 50)
        first.mergedIntoIdentifier = second.recordIdentifier
        second.mergedIntoIdentifier = first.recordIdentifier
        // Outside the pair, so not a candidate, though it was created before both.
        third.mergedIntoIdentifier = second.recordIdentifier
        #expect(try standingMilks() == [first])
    }

    @Test func ofTwoCreatedAtOneMomentTheLowerIdentifierIsTheKeeper() throws {
        let lower = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000001"))
        let higher = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000002"))
        let first = try value("Cow", createdAt: 100, identifier: higher)
        let second = try value("Cow", createdAt: 100, identifier: lower)
        first.mergedIntoIdentifier = second.recordIdentifier
        second.mergedIntoIdentifier = first.recordIdentifier
        #expect(try standingMilks() == [second])
        #expect(try book.value(ofKind: testBook.kind("milk"), named: "cow") === second)
    }

    @Test func aRemovedCopyIsRemovedAndItsKeeperStillStands() throws {
        let keeper = try value("Cow")
        let copy = try value("Cow", starterKey: "milk.cow")
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        record(.remove, of: copy.removalTarget, at: 100)
        #expect(try standingMilks() == [keeper])
    }

    // MARK: Not arrived

    @Test func aRecordStillShowingASchemaDefaultIsNotInTheBook() throws {
        testBook.insert(Cheese(name: "Half arrived", recordIdentifier: UnsetValue.identifier))
        testBook.insert(Cheese(name: "Half arrived", createdDate: UnsetValue.date))
        testBook.insert(
            AttributeValue(kindKey: "milk", name: "Cow", recordIdentifier: UnsetValue.identifier)
        )
        testBook.insert(Recipe(name: "Fondue", kind: .dish, createdDate: UnsetValue.date))
        let comte = book.addCheese()
        // A removal that has not arrived decides nothing.
        testBook.insert(
            Removal(target: comte.removalTarget, action: .remove, createdDate: UnsetValue.date)
        )

        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [comte])
        #expect(snapshot.recipes == [])
        #expect(try standingMilks() == [])
    }
}
