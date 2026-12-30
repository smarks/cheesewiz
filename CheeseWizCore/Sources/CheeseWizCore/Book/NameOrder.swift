import Foundation

/// The order of pages and of every list of names: by folded name, compared plainly, and
/// then by record identifier, so that two records of one name keep one order everywhere.
/// Names that begin with no letter, such as those not given yet, come after all others.
/// The comparison follows no locale: "page 9 of 40" has to mean the same page on a phone
/// set to Swedish and a Mac set to English.
enum NameOrder {
    /// Each name is folded once and each identifier read once, however long the list:
    /// reading a stored value costs far more than comparing two.
    static func sorted<Record: BookRecord>(
        _ records: some Sequence<Record>,
        by name: KeyPath<Record, String>
    ) -> [Record] {
        sortedWithFoldedNames(records, by: name).map(\.record)
    }

    /// The same order, with each record's folded name for a caller that goes on to use it.
    static func sortedWithFoldedNames<Record: BookRecord>(
        _ records: some Sequence<Record>,
        by name: KeyPath<Record, String>
    ) -> [(record: Record, foldedName: String)] {
        records
            .map {
                let folded = NameFolding.fold($0[keyPath: name])
                return (
                    group: firstLetter(ofFolded: folded) == nil ? 1 : 0,
                    folded: folded,
                    identifier: $0.recordIdentifier,
                    record: $0
                )
            }
            .sorted {
                ($0.group, $0.folded, $0.identifier) < ($1.group, $1.folded, $1.identifier)
            }
            .map { (record: $0.record, foldedName: $0.folded) }
    }

    /// The letter a folded name is listed under, if it begins with one.
    static func firstLetter(ofFolded name: String) -> Character? {
        name.first.flatMap { $0.isLetter ? $0 : nil }
    }
}
