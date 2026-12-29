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
