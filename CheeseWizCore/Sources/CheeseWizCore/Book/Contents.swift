import Foundation
import SwiftData

/// How Contents arranges the cheeses.
public enum ContentsGrouping: Hashable, Sendable {
    /// Under the first letter of each name.
    case alphabetical
    /// Under each value of one kind: by category, by region, by tag.
    case kind(AttributeKind)
}

/// Which cheeses Contents shows.
public enum ContentsFilter: CaseIterable, Sendable {
    case all
    /// With at least one tasting.
    case tasted
    /// With at least one batch.
    case made
    /// With neither a tasting nor a batch.
    case notYetTried

    func admits(_ row: ContentsRow) -> Bool {
        switch self {
        case .all: true
        case .tasted: row.isTasted
        case .made: row.isMade
        case .notYetTried: !row.isTasted && !row.isMade
        }
    }
}

/// One cheese in Contents.
public struct ContentsRow {
    public let cheese: Cheese
    public let tastingCount: Int
    public let batchCount: Int
    fileprivate let values: [ValueCatalog.Entry]

    /// The dot.
    public var isTasted: Bool { tastingCount > 0 }
    /// The triangle.
    public var isMade: Bool { batchCount > 0 }

    /// The cheese's values of one kind, in name order: its regions, for the right edge.
    public func values(ofKind kind: AttributeKind) -> [AttributeValue] {
        values.filter { $0.kindKey == kind.key }.map(\.value)
    }
}

public enum ContentsHeading: Hashable {
    /// The first letter of the names under it, in capitals.
    case letter(String)
    case value(AttributeValue)
    /// Grouped by a kind: the cheeses with no value of it ("No category"). Grouped by
    /// letter: the names that begin with none, such as a digit, and the cheeses not yet
    /// named.
    case none
}

/// A heading of Contents and the cheeses under it, in page order.
public struct ContentsGroup {
    public let heading: ContentsHeading
    public let rows: [ContentsRow]
}

extension BookSnapshot {
    /// The cheeses of Contents under their headings. A cheese with two values of the
    /// kind is under both. Headings are in name order, with the one for no value last,
    /// and a heading with no cheese to show is left out.
    public func contents(
        groupedBy grouping: ContentsGrouping,
        showing filter: ContentsFilter = .all
    ) throws -> [ContentsGroup] {
        let tastings = try pagesLogged(by: Tasting.self) { $0.cheese }
        let batches = try pagesLogged(by: Batch.self) { $0.cheese }
        var groups = Groups()
        for cheese in cheeses {
            let row = ContentsRow(
                cheese: cheese,
                tastingCount: tastings[ObjectIdentifier(cheese)] ?? 0,
                batchCount: batches[ObjectIdentifier(cheese)] ?? 0,
                values: entries(tickedOn: cheese)
            )
            guard filter.admits(row) else { continue }
            switch grouping {
            case .alphabetical:
                groups.add(row, under: Self.letterHeading(of: cheese))
            case .kind(let kind):
                let ofKind = row.values.filter { $0.kindKey == kind.key }
                if ofKind.isEmpty { groups.add(row, under: .none) }
                for entry in ofKind { groups.add(row, under: .value(entry.value), rank: entry.rank) }
            }
        }
        return groups.inOrder()
    }

    /// How many logs of one kind each cheese has, read in one fetch and counted by the
    /// cheese each belongs to. Asking each cheese for its logs would be a read apiece.
    private func pagesLogged<Log: BookRecord>(
        by model: Log.Type,
        on cheese: (Log) -> Cheese?
    ) throws -> [ObjectIdentifier: Int] {
        var counts: [ObjectIdentifier: Int] = [:]
        for log in try context.fetch(FetchDescriptor<Log>()) where log.hasArrived {
            if let page = cheese(log) { counts[ObjectIdentifier(page), default: 0] += 1 }
        }
        return counts
    }

    private static func letterHeading(of cheese: Cheese) -> ContentsHeading {
        guard let letter = NameOrder.firstLetter(ofFolded: NameFolding.fold(cheese.name)) else {
            return .none
        }
        return .letter(String(letter).uppercased())
    }

    /// The groups as they fill. Cheeses come in page order, so the rows of each group are
    /// in page order, and letters come in the order of the alphabet.
    private struct Groups {
        private var rows: [ContentsHeading: [ContentsRow]] = [:]
        /// Where each heading stands: a value's place in name order, a letter's turn.
        private var ranks: [ContentsHeading: Int] = [:]

        mutating func add(_ row: ContentsRow, under heading: ContentsHeading, rank: Int? = nil) {
            if ranks[heading] == nil { ranks[heading] = rank ?? ranks.count }
            rows[heading, default: []].append(row)
        }

        func inOrder() -> [ContentsGroup] {
            rows.keys
                .sorted { first, second in
                    // The heading for none goes last.
                    if first == .none || second == .none { return second == .none && first != .none }
                    return ranks[first, default: 0] < ranks[second, default: 0]
                }
                .map { ContentsGroup(heading: $0, rows: rows[$0] ?? []) }
        }
    }
}
