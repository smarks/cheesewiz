import Foundation

/// A day of the calendar, such as the one a cheese was tasted on. It is the same day
/// wherever it is read, which a moment is not: nine in the evening in New York is already
/// the next day in Paris. The dates of the logs are days. A photo's is a moment.
///
/// A record stores a day as a `Date`, noon in GMT, and gives it out only as a `Day`, so
/// that no moment can be stored, shown or compared in its place.
public struct Day: Hashable, Strideable, Sendable {
    /// Counted from January 1, 2001, on which Foundation's dates begin.
    private let number: Int

    /// No day in GMT is longer or shorter: its clocks are never changed.
    private static let seconds: TimeInterval = 86_400

    /// The day it is in a time zone at a moment.
    public init(of moment: Date, in zone: TimeZone) {
        let sinceFirstDay =
            moment.timeIntervalSinceReferenceDate + TimeInterval(zone.secondsFromGMT(for: moment))
        number = Int((sinceFirstDay / Self.seconds).rounded(.down))
    }

    /// The day a record has stored.
    init(stored date: Date) {
        self.init(of: date, in: .gmt)
    }

    /// What a record stores for the day.
    var stored: Date { noon(in: .gmt) }

    private init(number: Int) {
        self.number = number
    }

    /// The day it is now where the reader is.
    public static var today: Day { Day(of: .now, in: .current) }

    /// Noon of the day in a time zone, for the system's date picker, which works with
    /// moments. `init(of:in:)` makes the day of it again.
    public func noon(in zone: TimeZone) -> Date {
        let noon = Date(timeIntervalSinceReferenceDate: (TimeInterval(number) + 0.5) * Self.seconds)
        return noon - TimeInterval(zone.secondsFromGMT(for: noon))
    }

    public func distance(to other: Day) -> Int { other.number - number }

    public func advanced(by days: Int) -> Day { Day(number: number + days) }

    /// In the reader's own way of writing a date.
    public func formatted(_ style: Date.FormatStyle.DateStyle = .abbreviated) -> String {
        stored.formatted(Date.FormatStyle(date: style, time: .omitted, timeZone: .gmt))
    }

    /// The month and the day, for where there is little room, with the year only when it is
    /// not the one it is today.
    public func formattedBriefly(today: Day = .today) -> String {
        var calendar = Calendar.current
        calendar.timeZone = .gmt
        let style = Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day()
        let isThisYear = calendar.isDate(stored, equalTo: today.stored, toGranularity: .year)
        return stored.formatted(isThisYear ? style : style.year())
    }
}
