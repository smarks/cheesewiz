import Foundation
import SwiftData

/// How Contents arranges the cheeses.
public enum ContentsGrouping: Hashable, Sendable {
    /// Under the first letter of each name.
    case alphabetical
    /// Under each value of one kind: by category, by region, by tag.
    case kind(AttributeKind)
    /// Under the stars of each cheese's average rating, the best first.
    case rating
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
    /// The rating the cheese's page shows. Nil when none of its tastings is rated.
    public let averageRating: AverageRating?
    /// The day of its latest tasting, rated or not. Nil when there is none.
    public let lastTasted: Day?
    fileprivate let values: [ValueCatalog.Entry]

    public var isTasted: Bool { tastingCount > 0 }
    /// The triangle.
    public var isMade: Bool { batchCount > 0 }

    /// The cheese's values of one kind, in name order: its regions, for under the name.
    public func values(ofKind kind: AttributeKind) -> [AttributeValue] {
        values.filter { $0.kindKey == kind.key }.map(\.value)
    }

    /// Rows given in page order, with the best rated first. Of equal ratings the cheese
    /// tasted most recently is first, and then page order holds. The cheeses with no rating
    /// follow by the same rule, so that those never tasted are last.
    static func bestFirst(_ rows: [ContentsRow]) -> [ContentsRow] {
        rows.enumerated()
            .map { page, row in
                (
                    halfStars: row.averageRating?.halfStars ?? 0,
                    tasted: row.lastTasted?.stored ?? .distantPast, page: page, row: row
                )
            }
            .sorted {
                ($1.halfStars, $1.tasted, $0.page) < ($0.halfStars, $0.tasted, $1.page)
            }
            .map(\.row)
    }
}

public enum ContentsHeading: Hashable {
    /// The first letter of the names under it, in capitals.
    case letter(String)
    case value(AttributeValue)
    /// The average ratings with this many whole stars: for 4, those of 4 and of 4½.
    case stars(Int)
    /// Grouped by rating: the cheeses tasted and not rated.
    case unrated
    /// Grouped by a kind: the cheeses with no value of it ("No category"). Grouped by
    /// letter: the names that begin with none, such as a digit, and the cheeses not yet
    /// named. Grouped by rating: the cheeses not tasted.
    case none
}

/// A heading of Contents and the cheeses under it: the best first when they are grouped by
/// rating, and otherwise in page order.
public struct ContentsGroup {
    public let heading: ContentsHeading
    public let rows: [ContentsRow]

    /// The heading with only some of its cheeses under it, in the same order. Nil when it has
    /// none of them.
    public func keeping(_ isKept: (Cheese) -> Bool) -> ContentsGroup? {
        let kept = rows.filter { isKept($0.cheese) }
        return kept.isEmpty ? nil : ContentsGroup(heading: heading, rows: kept)
    }
}

extension BookSnapshot {
    /// The cheeses of Contents under their headings. A cheese with two values of the
    /// kind is under both. Headings are in name order, or from five stars down, with the one
    /// for no value last, and a heading with no cheese to show is left out.
    public func contents(
        groupedBy grouping: ContentsGrouping,
        showing filter: ContentsFilter = .all
    ) throws -> [ContentsGroup] {
        let inPageOrder = try contentsRows()
        let rows = grouping == .rating ? ContentsRow.bestFirst(inPageOrder) : inPageOrder
        var groups = Groups()
        for row in rows where filter.admits(row) {
            switch grouping {
            case .alphabetical:
                groups.add(row, under: Self.letterHeading(of: row.cheese))
            case .kind(let kind):
                let ofKind = row.values.filter { $0.kindKey == kind.key }
                if ofKind.isEmpty { groups.add(row, under: .none) }
                for entry in ofKind { groups.add(row, under: .value(entry.value), rank: entry.rank) }
            case .rating:
                groups.add(row, under: Self.ratingHeading(of: row))
            }
        }
        return groups.inOrder()
    }

    /// A row for every cheese in the book, in page order.
    func contentsRows() throws -> [ContentsRow] {
        let tastings = try logsByPage(of: Tasting.self) { $0.cheese }
        let batches = try logsByPage(of: Batch.self) { $0.cheese }
        return cheeses.map { cheese in
            let itsTastings = tastings[ObjectIdentifier(cheese)] ?? []
            return ContentsRow(
                cheese: cheese,
                tastingCount: itsTastings.count,
                batchCount: batches[ObjectIdentifier(cheese)]?.count ?? 0,
                averageRating: AverageRating(ofTastings: itsTastings),
                lastTasted: itsTastings.map(\.day).max(),
                values: entries(tickedOn: cheese)
            )
        }
    }

    /// The logs of one kind that each cheese has, read in one fetch and sorted out by the
    /// cheese each belongs to. Asking each cheese for its logs would be a read apiece.
    private func logsByPage<Log: BookRecord>(
        of model: Log.Type,
        on cheese: (Log) -> Cheese?
    ) throws -> [ObjectIdentifier: [Log]] {
        var logs: [ObjectIdentifier: [Log]] = [:]
        for log in try context.fetch(FetchDescriptor<Log>()) where log.hasArrived {
            if let page = cheese(log) { logs[ObjectIdentifier(page), default: []].append(log) }
        }
        return logs
    }

    private static func ratingHeading(of row: ContentsRow) -> ContentsHeading {
        if let rating = row.averageRating { return .stars(rating.halfStars / 2) }
        return row.isTasted ? .unrated : .none
    }

    private static func letterHeading(of cheese: Cheese) -> ContentsHeading {
        guard let letter = NameOrder.firstLetter(ofFolded: NameFolding.fold(cheese.name)) else {
            return .none
        }
        return .letter(String(letter).uppercased())
    }

    /// The groups as they fill. The rows of each group stay in the order they come in. In page
    /// order the letters come in the order of the alphabet, and with the best rated first the
    /// stars come from five down.
    private struct Groups {
        private var rows: [ContentsHeading: [ContentsRow]] = [:]
        /// Where each heading stands: a value's place in name order, the turn of any other.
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
