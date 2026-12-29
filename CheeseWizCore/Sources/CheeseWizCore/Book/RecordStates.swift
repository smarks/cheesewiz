import Foundation

/// Where a record stands in the book.
enum RecordState: Equatable {
    /// In the book.
    case standing
    /// The latest `Removal` naming it is a removal.
    case removed
    /// The latest `Removal` naming it carries an action this version does not know. The
    /// record is hidden, is not in Deleted, and is not destroyed by itself. A photo that
    /// is set aside still goes with the tasting, journal entry or batch it is on when the
    /// reader deletes that, and with its page when the page is deleted permanently.
    case setAside
    /// A duplicate, hidden behind the keeper with this identifier.
    case folded(into: UUID)
}

/// The state of every record of one model, worked out once from the removals and the
/// merged-into marks. The answer depends on the records and not on the order they were
/// read in.
///
/// What the removals say of a record comes first. A merged-into mark is then followed
/// only to a keeper that is here, can be a duplicate of the record, and is treated by the
/// removals as the record is. So a copy whose keeper is removed, or has not yet arrived
/// from another device, stands by itself: a removal covers what it names and no more,
/// and nothing should vanish while its keeper is on the way. Removed copies of a removed
/// keeper stay behind it, as one entry in Deleted.
struct RecordStates<Record: Foldable> {
    /// Every record that has arrived, in the order that picks a keeper among duplicates:
    /// created first, and of two created at one moment, the lower identifier. Both are
    /// synced, so every device agrees. Every list this type gives keeps that order.
    private let records: [Record]
    private let positions: [UUID: Int]
    /// The same positions by the record itself, which costs nothing to ask a record for,
    /// where reading its identifier from the store does.
    private let positionsOfRecords: [ObjectIdentifier: Int]
    private let dispositions: [RemovalLedger.Disposition]
    private let keepers: [Int]
    private let copies: [Int: [Record]]

    init(_ all: [Record], ledger: RemovalLedger) {
        // Each stored value is read once: reading one costs far more than comparing two.
        let ordered = all.filter(\.hasArrived)
            .map { (created: $0.createdDate, identifier: $0.recordIdentifier, record: $0) }
            .sorted { ($0.created, $0.identifier) < ($1.created, $1.identifier) }
        var records: [Record] = []
        var positions: [UUID: Int] = [:]
        for entry in ordered where positions[entry.identifier] == nil {
            // Two records never share an identifier. If a damaged store held two, the one
            // created first is read and the other is treated as not arrived.
            positions[entry.identifier] = records.count
            records.append(entry.record)
        }
        let dispositions = records.map { ledger.disposition(of: $0.removalTarget) }
        let marks = records.indices.map { position -> Int? in
            guard let mark = records[position].mergedIntoIdentifier, let keeper = positions[mark],
                dispositions[keeper] == dispositions[position],
                records[position].canFold(into: records[keeper])
            else { return nil }
            return keeper
        }

        var keepers: [Int?] = Array(repeating: nil, count: records.count)
        for start in records.indices {
            Self.findKeeper(of: start, following: marks, known: &keepers)
        }
        var copies: [Int: [Record]] = [:]
        for position in records.indices {
            if let keeper = keepers[position], keeper != position {
                copies[keeper, default: []].append(records[position])
            }
        }
        self.records = records
        self.positions = positions
        positionsOfRecords = Dictionary(
            uniqueKeysWithValues: records.indices.map { (ObjectIdentifier(records[$0]), $0) }
        )
        self.dispositions = dispositions
        self.keepers = records.indices.map { keepers[$0] ?? $0 }
        self.copies = copies
    }

    /// Follows merged-into marks from one record to its keeper, noting the keeper of
    /// every record passed on the way.
    private static func findKeeper(of start: Int, following marks: [Int?], known: inout [Int?]) {
        var path: [Int] = []
        var current = start
        var keeper = start
        while true {
            if let found = known[current] {
                keeper = found
                break
            }
            if let loopStart = path.firstIndex(of: current) {
                // Records marked as merged into each other, as two devices can leave
                // them: of those in the loop, the one created first is the keeper. A
                // record that only leads into the loop is not a candidate.
                keeper = current
                for member in path[loopStart...] where member < keeper { keeper = member }
                break
            }
            path.append(current)
            guard let next = marks[current] else {
                keeper = current
                break
            }
            current = next
        }
        for position in path { known[position] = keeper }
    }

    /// Nil for a record that has not arrived.
    func state(of record: Record) -> RecordState? {
        guard let position = position(of: record) else { return nil }
        switch dispositions[position] {
        case .removed: return .removed
        case .setAside: return .setAside
        case .inBook:
            let keeper = keepers[position]
            return keeper == position ? .standing : .folded(into: records[keeper].recordIdentifier)
        }
    }

    /// The records in the book: neither removed, set aside, nor folded behind another.
    var standing: [Record] {
        keepers(where: .inBook)
    }

    /// What a Deleted list shows: each removed record, with the removed copies folded
    /// into it counted as part of it.
    var deleted: [Record] {
        keepers(where: .removed)
    }

    /// The standing record this one is shown as: itself, or the keeper it is folded into.
    /// Nil for a record that is removed, set aside or not arrived.
    func keeper(of record: Record) -> Record? {
        guard let position = position(of: record), dispositions[position] == .inBook else {
            return nil
        }
        return records[keepers[position]]
    }

    /// A keeper, first, and the copies folded into it.
    func family(of keeper: Record) -> [Record] {
        guard let position = position(of: keeper) else { return [keeper] }
        return [keeper] + (copies[position] ?? [])
    }

    /// The whole family a record belongs to, whichever member is given.
    func family(containing record: Record) -> [Record] {
        guard let position = position(of: record) else { return [record] }
        return family(of: records[keepers[position]])
    }

    private func keepers(where disposition: RemovalLedger.Disposition) -> [Record] {
        records.indices.filter { dispositions[$0] == disposition && keepers[$0] == $0 }
            .map { records[$0] }
    }

    /// The record read under this identifier, whatever its state.
    func record(withIdentifier identifier: UUID) -> Record? {
        positions[identifier].map { records[$0] }
    }

    private func position(of record: Record) -> Int? {
        positionsOfRecords[ObjectIdentifier(record)]
    }
}
