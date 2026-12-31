/// A rating out of five stars, on a tasting and on a batch's verdict.
public enum StarRating: Int, CaseIterable, Comparable, Sendable {
    case one = 1
    case two
    case three
    case four
    case five

    public static func < (left: StarRating, right: StarRating) -> Bool {
        left.rawValue < right.rawValue
    }
}

/// The mean of several ratings, to the half star.
public struct AverageRating: Hashable, Sendable {
    /// From 2, one star, to 10, five stars.
    public let halfStars: Int

    public var stars: Double { Double(halfStars) / 2 }

    /// Nil when there is nothing to average. A mean that falls midway between two half
    /// stars is given the higher, so 3.25 shows as three and a half.
    init?(of ratings: [StarRating]) {
        guard !ratings.isEmpty else { return nil }
        let stars = ratings.map(\.rawValue).reduce(0, +)
        // Twice the mean, rounded to a whole number, worked in whole numbers throughout.
        halfStars = (4 * stars + ratings.count) / (2 * ratings.count)
    }

    /// A cheese's rating: the mean of its rated tastings. Nil when none of them is rated.
    init?(ofTastings tastings: [Tasting]) {
        self.init(of: tastings.compactMap(\.rating))
    }
}
