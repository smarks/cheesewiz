import CheeseWizCore

/// What a cheese's logs add up to, for the line beside its name.
struct LogSummary {
    let tastingCount: Int
    let batchCount: Int
    /// Nil when no tasting is rated.
    let averageRating: AverageRating?

    var isEmpty: Bool { tastingCount == 0 && batchCount == 0 }

    init(of cheese: Cheese, in snapshot: BookSnapshot) {
        tastingCount = snapshot.tastings(of: cheese).count
        batchCount = snapshot.batches(of: cheese).count
        averageRating = snapshot.averageRating(of: cheese)
    }
}
