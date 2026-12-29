import Foundation
import SwiftData

/// The attribute values and tags as they stand, and which of them each cheese shows.
/// This is the one place that decides either, for the snapshot and for `Book` alike.
///
/// Each kind is worked out by itself. Values fold only within their kind, and reading
/// one kind then gives the same answers for it as reading them all, whatever the other
/// kinds hold.
struct ValueReading {
    let ledger: RemovalLedger
    private let kinds: [RecordStates<AttributeValue>]
    /// Which of `kinds` holds each value. Kept by the record itself, which costs
    /// nothing to ask for, where reading its kind from the store does.
    private let kindOfValues: [ObjectIdentifier: Int]

    /// Reads the values of one kind, or of every kind.
    init(in context: ModelContext, ledger: RemovalLedger, kindKey: String? = nil) throws {
        var values = FetchDescriptor<AttributeValue>()
        if let kindKey {
            values.predicate = #Predicate { $0.kindKey == kindKey }
        }
        let ofKinds = Dictionary(grouping: try context.fetch(values), by: \.kindKey).values
        var kindOfValues: [ObjectIdentifier: Int] = [:]
        for (kind, itsValues) in ofKinds.enumerated() {
            for value in itsValues { kindOfValues[ObjectIdentifier(value)] = kind }
        }
        self.ledger = ledger
        self.kindOfValues = kindOfValues
        kinds = ofKinds.map { RecordStates($0, ledger: ledger) }
    }

    /// The values in the book. Those of one kind come together, in the order that picks
    /// a keeper among duplicates.
    var standing: [AttributeValue] {
        kinds.flatMap(\.standing)
    }

    /// Nil for a value that has not arrived, or that this reading did not read.
    func state(of value: AttributeValue) -> RecordState? {
        states(holding: value)?.state(of: value)
    }

    /// The standing value this one is shown as: itself, or the keeper it is folded into.
    func keeper(of value: AttributeValue) -> AttributeValue? {
        states(holding: value)?.keeper(of: value)
    }

    /// A keeper, first, and the copies folded into it.
    func family(of keeper: AttributeValue) -> [AttributeValue] {
        states(holding: keeper)?.family(of: keeper) ?? [keeper]
    }

    /// The whole family a value belongs to, whichever member is given.
    func family(containing value: AttributeValue) -> [AttributeValue] {
        states(holding: value)?.family(containing: value) ?? [value]
    }

    private func states(holding value: AttributeValue) -> RecordStates<AttributeValue>? {
        kindOfValues[ObjectIdentifier(value)].map { kinds[$0] }
    }

    /// The targets that record this family's ticks on this cheese: one for each starter
    /// key in the family, and none unless the cheese is starter content too. Any other
    /// tick is only a link, and unticking it only removes the link.
    func tickTargets(of family: [AttributeValue], on cheese: Cheese) -> Set<RemovalTarget> {
        guard let cheeseKey = cheese.starterKey else { return [] }
        return Set(
            family.compactMap(\.starterKey).map {
                .starterTick(cheese: StarterKey(stored: cheeseKey), value: StarterKey(stored: $0))
            }
        )
    }

    func isLinked(_ family: [AttributeValue], to cheese: Cheese) -> Bool {
        (cheese.attributeValues ?? []).contains { linked in family.contains { $0 === linked } }
    }

    /// Whether a cheese's page shows a family's value: some member is ticked on it, and
    /// no record of the tick says otherwise. A second copy of a starter cheese arrives
    /// with its ticks in place, and the record is what says one of them was removed.
    func shows(_ family: [AttributeValue], on cheese: Cheese) -> Bool {
        isLinked(family, to: cheese)
            && tickTargets(of: family, on: cheese)
                .allSatisfy { ledger.disposition(of: $0) == .inBook }
    }

    /// The values and tags a cheese's page shows, each once, as its keeper.
    func shown(on cheese: Cheese) -> [AttributeValue] {
        var seen = Set<ObjectIdentifier>()
        return (cheese.attributeValues ?? []).compactMap { linked in
            guard let keeper = keeper(of: linked),
                seen.insert(ObjectIdentifier(keeper)).inserted,
                shows(family(of: keeper), on: cheese)
            else { return nil }
            return keeper
        }
    }
}
