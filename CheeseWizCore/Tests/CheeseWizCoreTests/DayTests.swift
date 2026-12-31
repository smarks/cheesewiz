import Foundation
import Testing

@testable import CheeseWizCore

struct DayTests {
    private static func zone(_ identifier: String) throws -> TimeZone {
        try #require(TimeZone(identifier: identifier))
    }

    /// The moment a clock in a time zone shows, such as "2026-10-03 21:00".
    private static func moment(_ clock: String, in zone: TimeZone) throws -> Date {
        let style = Date.ISO8601FormatStyle(dateTimeSeparator: .space, timeZone: zone)
            .year().month().day().time(includingFractionalSeconds: false)
        return try Date("\(clock):00", strategy: style)
    }

    // MARK: The same day everywhere

    private static let mark = "read: "
    private static let zones = [
        "America/New_York", "Europe/Paris", "Pacific/Honolulu", "Pacific/Auckland",
    ]

    /// Puts the whole process in another time zone, and so is for an exit test's child.
    private static func goTo(_ identifier: String) {
        setenv("TZ", identifier, 1)
        NSTimeZone.resetSystemTimeZone()
        guard TimeZone.current.identifier == identifier else {
            ExitTestChild.fail("the time zone is \(TimeZone.current), not \(identifier)")
        }
    }

    /// For an exit test's child, which goes from one time zone to another. A batch is
    /// made at nine in the evening in New York, and opened there late on another evening. A
    /// second is made in Auckland, six hours before the first and on the next day. In each
    /// time zone it prints the day the first was made on, its age, and which is the later.
    private static func printReadings() -> Never {
        ExitTestChild.endIfStillRunningAfterHalfAMinute()
        do {
            let testBook = try TestBook()
            let cheese = testBook.addCheese()
            let (home, away) = (try zone("America/New_York"), try zone("Pacific/Auckland"))
            let evening = try moment("2026-10-03 21:00", in: home)
            let first = try testBook.book.addBatch(to: cheese, madeOn: Day(of: evening, in: home))
            first.dayOpened = Day(of: try moment("2026-12-20 23:30", in: home), in: home)
            let morning = try moment("2026-10-04 08:00", in: away)
            try testBook.book.addBatch(to: cheese, madeOn: Day(of: morning, in: away))
            guard morning < evening else { ExitTestChild.fail("the second is not the earlier") }
            try testBook.book.save()

            for identifier in zones {
                goTo(identifier)
                for batch in try testBook.saved(Batch.self) where batch.dayOpened != nil {
                    let listed = try Book(context: #require(batch.modelContext)).snapshot()
                        .batches(of: #require(batch.cheese))
                    let age = Aging(madeOn: batch.dayMade, openedOn: batch.dayOpened, today: .today)
                    print("\(mark)\(batch.dayMade.formatted()), \(age), \(listed.last === batch)")
                }
            }
        } catch {
            ExitTestChild.fail("\(error)")
        }
        exit(EXIT_SUCCESS)
    }

    @Test(.timeLimit(.minutes(1)))
    func aBatchMadeLateInTheEveningHasOneDayOrderAndAgeEverywhere() async throws {
        let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
            DayTests.printReadings()
        }
        let printed = ExitTestChild.output(of: result).split(whereSeparator: \.isNewline)
            .map(String.init).filter { $0.hasPrefix(Self.mark) }
        let made = try day("2026-10-03").formatted()
        let reading = "\(Self.mark)\(made), \(Aging.days(78)), true"
        #expect(printed == Self.zones.map { _ in reading })
    }

    /// Between these two islands there are 25 hours, so that it is never the same day on
    /// both.
    @Test(.timeLimit(.minutes(1))) func todayIsTheReadersOwnDay() async {
        let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
            ExitTestChild.endIfStillRunningAfterHalfAMinute()
            DayTests.goTo("Pacific/Pago_Pago")
            let west = Day.today
            DayTests.goTo("Pacific/Kiritimati")
            if Day.today <= west { ExitTestChild.fail("it is \(west) on both islands") }
            exit(EXIT_SUCCESS)
        }
        _ = ExitTestChild.output(of: result)
    }

    // MARK: Clocks that change

    @Test(arguments: [
        // One hour is missing in New York, and one comes twice.
        ("America/New_York", "2026-03-07", "2026-03-08", "2026-03-09", "00:30"),
        ("America/New_York", "2026-10-31", "2026-11-01", "2026-11-02", "00:30"),
        // In São Paulo the clocks went from midnight to one o'clock.
        ("America/Sao_Paulo", "2018-11-03", "2018-11-04", "2018-11-05", "01:30"),
    ])
    func aDayOnWhichTheClocksChangeIsOneDay(
        zone identifier: String,
        before: String,
        changing: String,
        after: String,
        early: String
    ) throws {
        let zone = try Self.zone(identifier)
        func days(at clock: String) throws -> [Day] {
            try [before, changing, after].map {
                Day(of: try Self.moment("\($0) \(clock)", in: zone), in: zone)
            }
        }
        let expected = try [before, changing, after].map(day)
        #expect(try days(at: early) == expected)
        #expect(try days(at: "23:30") == expected)
        #expect(expected[0].distance(to: expected[1]) == 1)
        #expect(expected[0].distance(to: expected[2]) == 2)
    }

    @Test func aDayGoesToTheDatePickerAndComesBackAsItselfInEveryTimeZone() throws {
        let first = try day("2026-01-01")
        for identifier in TimeZone.knownTimeZoneIdentifiers {
            let zone = try Self.zone(identifier)
            for count in 0..<365 {
                let day = first.advanced(by: count)
                try #require(Day(of: day.noon(in: zone), in: zone) == day, "\(identifier)")
            }
        }
    }

    // MARK: What is stored

    @Test func aBriefDateHasItsYearOnlyWhenThatIsNotThisYear() throws {
        let newYearsEve = try day("2026-12-31")
        #expect(!newYearsEve.formattedBriefly(today: try day("2026-01-01")).contains("2026"))
        #expect(newYearsEve.formattedBriefly(today: newYearsEve.advanced(by: 1)).contains("2026"))
    }

    @Test func aRecordStoresNoonInGMT() throws {
        #expect(try day("2026-10-03").stored == Self.moment("2026-10-03 12:00", in: .gmt))
    }

    @Test func aRecordGivesBackTheDaysItWasGiven() throws {
        let testBook = try TestBook()
        let (made, opened) = (try day("2026-10-03"), try day("2026-12-20"))
        let batch = try testBook.book.addBatch(to: testBook.addCheese(), madeOn: made)
        batch.dayOpened = opened
        try testBook.book.addJournalEntry(to: batch, on: opened)
        try testBook.book.save()
        let saved = try #require(testBook.saved(Batch.self).first)
        #expect(saved.dayMade == made)
        #expect(saved.dayOpened == opened)
        #expect(saved.journalEntries?.map(\.day) == [opened])
        batch.dayOpened = nil
        #expect(batch.dayOpened == nil)
    }
}
