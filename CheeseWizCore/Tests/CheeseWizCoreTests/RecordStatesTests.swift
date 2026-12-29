import Foundation
import Testing

@testable import CheeseWizCore

/// The states are built here from arrays in every order, because the order a store hands
/// records over is not fixed, and no answer may depend on it.
struct RecordStatesTests {
    /// A value of the milk kind, created at a second of its own unless told otherwise.
    private func value(
        _ name: String,
        created seconds: TimeInterval,
        kindKey: String = "milk",
        identifier: UUID = UUID()
    ) -> AttributeValue {
        AttributeValue(
            kindKey: kindKey,
            name: name,
            recordIdentifier: identifier,
            createdDate: Date(timeIntervalSinceReferenceDate: seconds)
        )
    }

    private func mark(_ copy: AttributeValue, into keeper: AttributeValue) {
        copy.mergedIntoIdentifier = keeper.recordIdentifier
    }

    private func ledger(
        removing removed: [AttributeValue] = [],
        settingAside setAside: [AttributeValue] = []
    ) -> RemovalLedger {
        RemovalLedger(
            removed.map { Removal(target: $0.removalTarget, action: .remove) }
                + setAside.map { Removal(target: $0.removalTarget, action: .unknown("archive")) }
        )
    }

    /// One line for each record and each list, so that two readings can be compared whole.
    private func reading(of records: [AttributeValue], _ ledger: RemovalLedger) -> [String] {
        let states = RecordStates(records, ledger: ledger)
        // Of two records with one identifier, the name is the first created's, as the
        // states are meant to read it; this helper must not depend on the order either.
        let names = Dictionary(
            records.sorted { $0.createdDate < $1.createdDate }.map { ($0.recordIdentifier, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        let lines = records.map { record -> String in
            let state =
                switch states.state(of: record) {
                case .standing: "standing"
                case .removed: "removed"
                case .setAside: "set aside"
                case .folded(let keeper): "folded into \(names[keeper] ?? "?")"
                case nil: "not read"
                }
            let family = states.family(containing: record).map(\.name).joined(separator: " ")
            return "\(record.name): \(state); keeper \(states.keeper(of: record)?.name ?? "none"); "
                + "family \(family)"
        }
        return lines.sorted() + [
            "standing: " + states.standing.map(\.name).joined(separator: " "),
            "deleted: " + states.deleted.map(\.name).joined(separator: " "),
        ]
    }

    /// The one reading every order of the records gives.
    private func readingInEveryOrder(
        of records: [AttributeValue],
        _ ledger: RemovalLedger = RemovalLedger([])
    ) throws -> [String] {
        let orders = records.count <= 6 ? permutations(of: records) : manyOrders(of: records)
        let readings = Set(orders.map { reading(of: $0, ledger) })
        #expect(readings.count == 1)
        return try #require(readings.first)
    }

    @Test func recordsWithNoMarksStandInTheOrderTheyWereCreated() throws {
        let records = [value("Cow", created: 3), value("Goat", created: 1), value("Sheep", created: 2)]
        #expect(try readingInEveryOrder(of: records).suffix(2) == [
            "standing: Goat Sheep Cow", "deleted: ",
        ])
    }

    @Test func ofTwoCreatedAtOneMomentTheLowerIdentifierComesFirst() throws {
        let low = try #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000A"))
        let high = try #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000B"))
        let records = [
            value("High", created: 1, identifier: high), value("Low", created: 1, identifier: low),
        ]
        mark(records[0], into: records[1])
        mark(records[1], into: records[0])
        #expect(try readingInEveryOrder(of: records) == [
            "High: folded into Low; keeper Low; family Low High",
            "Low: standing; keeper Low; family Low High",
            "standing: Low", "deleted: ",
        ])
    }

    @Test func aRecordMarkedAsMergedIntoItselfStands() throws {
        let cow = value("Cow", created: 1)
        mark(cow, into: cow)
        #expect(try readingInEveryOrder(of: [cow]) == [
            "Cow: standing; keeper Cow; family Cow", "standing: Cow", "deleted: ",
        ])
    }

    /// The keeper of a loop is the member created first. The records that only lead into
    /// the loop are older than every member here, and still are not chosen.
    @Test func aLoopOfThreeWithATailFoldsIntoTheLoopsFirstCreated() throws {
        let tailEnd = value("TailEnd", created: 1)
        let tail = value("Tail", created: 2)
        let third = value("Third", created: 5)
        let first = value("First", created: 3)
        let second = value("Second", created: 4)
        mark(tailEnd, into: tail)
        mark(tail, into: third)
        mark(third, into: first)
        mark(first, into: second)
        mark(second, into: third)
        #expect(try readingInEveryOrder(of: [tailEnd, tail, third, first, second]) == [
            "First: standing; keeper First; family First TailEnd Tail Second Third",
            "Second: folded into First; keeper First; family First TailEnd Tail Second Third",
            "Tail: folded into First; keeper First; family First TailEnd Tail Second Third",
            "TailEnd: folded into First; keeper First; family First TailEnd Tail Second Third",
            "Third: folded into First; keeper First; family First TailEnd Tail Second Third",
            "standing: First", "deleted: ",
        ])
    }

    /// A removal covers what it names and no more: the copy behind a removed record
    /// stands by itself, and the removed record is not its keeper's copy.
    @Test func aRemovedRecordInTheMiddleOfAChainCutsIt() throws {
        let keeper = value("Keeper", created: 1)
        let middle = value("Middle", created: 2)
        let last = value("Last", created: 3)
        mark(last, into: middle)
        mark(middle, into: keeper)
        #expect(try readingInEveryOrder(of: [keeper, middle, last], ledger(removing: [middle])) == [
            "Keeper: standing; keeper Keeper; family Keeper",
            "Last: standing; keeper Last; family Last",
            "Middle: removed; keeper none; family Middle",
            "standing: Keeper Last", "deleted: Middle",
        ])
    }

    @Test func aLoopOfTwoWithOneRemovedLeavesTheOtherStanding() throws {
        let older = value("Older", created: 1)
        let newer = value("Newer", created: 2)
        mark(older, into: newer)
        mark(newer, into: older)
        #expect(try readingInEveryOrder(of: [older, newer], ledger(removing: [older])) == [
            "Newer: standing; keeper Newer; family Newer",
            "Older: removed; keeper none; family Older",
            "standing: Newer", "deleted: Older",
        ])
    }

    @Test func aLoopOfThreeWithOneRemovedFoldsWhatStillLeadsToAStandingRecord() throws {
        let first = value("First", created: 1)
        let second = value("Second", created: 2)
        let third = value("Third", created: 3)
        mark(first, into: second)
        mark(second, into: third)
        mark(third, into: first)
        #expect(try readingInEveryOrder(of: [first, second, third], ledger(removing: [second])) == [
            "First: standing; keeper First; family First Third",
            "Second: removed; keeper none; family Second",
            "Third: folded into First; keeper First; family First Third",
            "standing: First", "deleted: Second",
        ])
    }

    /// One entry in Deleted, as the page was one page in the book.
    @Test func removedCopiesOfARemovedKeeperStayBehindIt() throws {
        let keeper = value("Keeper", created: 1)
        let copy = value("Copy", created: 2)
        let standing = value("Standing", created: 3)
        mark(copy, into: keeper)
        mark(standing, into: keeper)
        let removals = ledger(removing: [keeper, copy])
        #expect(try readingInEveryOrder(of: [keeper, copy, standing], removals) == [
            "Copy: removed; keeper none; family Keeper Copy",
            "Keeper: removed; keeper none; family Keeper Copy",
            "Standing: standing; keeper Standing; family Standing",
            "standing: Standing", "deleted: Keeper",
        ])
    }

    @Test func aRecordSetAsideIsNeitherStandingNorDeletedAndKeepsNoCopies() throws {
        let keeper = value("Keeper", created: 1)
        let copy = value("Copy", created: 2)
        mark(copy, into: keeper)
        let removals = ledger(settingAside: [keeper])
        #expect(try readingInEveryOrder(of: [keeper, copy], removals) == [
            "Copy: standing; keeper Copy; family Copy",
            "Keeper: set aside; keeper none; family Keeper",
            "standing: Copy", "deleted: ",
        ])
    }

    @Test func aMarkWhoseKeeperHasNotArrivedIsNotFollowed() throws {
        let copy = value("Copy", created: 2)
        copy.mergedIntoIdentifier = UUID()
        let unset = value("Unset", created: 1, identifier: UnsetValue.identifier)
        let late = value("Late", created: 3)
        mark(late, into: unset)
        #expect(try readingInEveryOrder(of: [copy, unset, late]) == [
            "Copy: standing; keeper Copy; family Copy",
            "Late: standing; keeper Late; family Late",
            "Unset: not read; keeper none; family Unset",
            "standing: Copy Late", "deleted: ",
        ])
    }

    /// Values fold only within their kind.
    @Test func aMarkThatCrossesKindsIsIgnored() throws {
        let milk = value("Goat", created: 1)
        let tag = value("goat", created: 2, kindKey: "tag")
        mark(tag, into: milk)
        #expect(try readingInEveryOrder(of: [milk, tag]) == [
            "Goat: standing; keeper Goat; family Goat",
            "goat: standing; keeper goat; family goat",
            "standing: Goat goat", "deleted: ",
        ])
    }

    /// No store should hold two, but a damaged one must still be read alike everywhere.
    @Test func ofTwoRecordsWithOneIdentifierTheOneCreatedFirstIsRead() throws {
        let shared = UUID()
        let first = value("First", created: 1, identifier: shared)
        let second = value("Second", created: 2, identifier: shared)
        let copy = value("Copy", created: 3)
        copy.mergedIntoIdentifier = shared
        #expect(try readingInEveryOrder(of: [first, second, copy]) == [
            "Copy: folded into First; keeper First; family First Copy",
            "First: standing; keeper First; family First Copy",
            "Second: not read; keeper none; family Second",
            "standing: First", "deleted: ",
        ])
    }

    @Test func onlyCopiesOfOneStarterCheeseFold() throws {
        let comteKey = try StarterKey("cheese.comte")
        func cheese(_ name: String, _ key: StarterKey?, created seconds: TimeInterval) throws -> Cheese {
            let date = Date(timeIntervalSinceReferenceDate: seconds)
            guard let key else { return Cheese(name: name, createdDate: date) }
            return try Cheese(starterKey: key, name: name, createdDate: date)
        }
        let comte = try cheese("Comté", comteKey, created: 1)
        let copy = try cheese("Comté copy", comteKey, created: 2)
        let brie = try cheese("Brie", try StarterKey("cheese.brie"), created: 3)
        let typed = try cheese("Typed", nil, created: 4)
        let other = try cheese("Other", nil, created: 5)
        for marked in [copy, brie, typed] { marked.mergedIntoIdentifier = comte.recordIdentifier }
        other.mergedIntoIdentifier = typed.recordIdentifier

        for order in permutations(of: [comte, copy, brie, typed, other]) {
            let states = RecordStates(order, ledger: RemovalLedger([]))
            #expect(states.standing.map(\.name) == ["Comté", "Brie", "Typed", "Other"])
            #expect(states.state(of: copy) == .folded(into: comte.recordIdentifier))
        }
    }
}
