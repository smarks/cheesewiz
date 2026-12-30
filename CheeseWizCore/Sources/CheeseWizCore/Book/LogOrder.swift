/// The order of a dated list, such as a cheese's tastings.
enum LogOrder {
    /// The logs that are there to show, newest first. Two of one date go by when they were
    /// made, and by identifier if that is one moment too, so that the order is the same
    /// each time the list is read.
    static func newestFirst<Log: BookRecord, When: Comparable>(
        _ logs: [Log],
        dated when: KeyPath<Log, When>
    ) -> [Log] {
        // Each stored value is read once: reading one costs far more than comparing two.
        logs.filter(\.isPresent)
            .map { log in
                (
                    when: log[keyPath: when], created: log.createdDate,
                    identifier: log.recordIdentifier, log: log
                )
            }
            .sorted {
                ($1.when, $1.created, $0.identifier) < ($0.when, $0.created, $1.identifier)
            }
            .map(\.log)
    }
}
