import Foundation

/// How long a batch has aged: from the day it was made to the day it was opened, or to
/// today while it is unopened. It is worked out when it is shown, and never stored.
public enum Aging: Equatable, Sendable {
    /// Made today, or opened on the day it was made.
    case lessThanADay
    case days(Int)
    case months(Int)
    /// The made-on date is still to come.
    case notMadeYet
    /// The two dates contradict each other, so there is no time between them.
    case openedBeforeMade

    /// A young cheese is spoken of in days, "78 days", and an older one in months.
    static let fewestMonths = 3

    /// An opened date still to come leaves the batch unopened.
    public init(madeOn: Day, openedOn: Day?, today: Day) {
        if let openedOn, openedOn < madeOn {
            self = .openedBeforeMade
            return
        }
        if today < madeOn {
            self = .notMadeYet
            return
        }
        let end = min(openedOn ?? today, today)
        let months = Self.wholeMonths(from: madeOn, to: end)
        let days = madeOn.distance(to: end)
        if months >= Self.fewestMonths {
            self = .months(months)
        } else {
            self = days == 0 ? .lessThanADay : .days(days)
        }
    }

    /// In the calendar the days are stored in, so that a batch has one age everywhere.
    private static func wholeMonths(from start: Day, to end: Day) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.dateComponents([.month], from: start.stored, to: end.stored).month ?? 0
    }
}
