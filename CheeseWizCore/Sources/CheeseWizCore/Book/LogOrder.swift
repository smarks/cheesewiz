import Foundation

/// The order of a dated list, such as a cheese's tastings.
enum LogOrder {
    /// The logs that are there to show, newest first. Two of one date go by identifier,
    /// so that the order is the same each time the list is read.
    static func newestFirst<Log: BookRecord>(_ logs: [Log], dated date: KeyPath<Log, Date>) -> [Log] {
        // Each stored value is read once: reading one costs far more than comparing two.
        logs.filter(\.isPresent)
            .map { (date: $0[keyPath: date], identifier: $0.recordIdentifier, log: $0) }
            .sorted { ($1.date, $0.identifier) < ($0.date, $1.identifier) }
            .map(\.log)
    }
}
