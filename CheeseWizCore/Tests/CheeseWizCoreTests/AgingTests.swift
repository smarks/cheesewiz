import Testing

@testable import CheeseWizCore

struct AgingTests {
    private func aging(
        from made: String,
        to opened: String?,
        today: String = "2030-01-01"
    ) throws -> Aging {
        Aging(madeOn: try day(made), openedOn: try opened.map(day), today: try day(today))
    }

    @Test(arguments: [
        ("2026-10-03", "2026-10-03", Aging.lessThanADay),
        ("2026-10-03", "2026-10-04", .days(1)),
        // The batch the wireframe shows.
        ("2026-10-03", "2026-12-20", .days(78)),
        ("2026-01-31", "2026-02-28", .days(28)),
        ("2026-10-03", "2026-11-03", .days(31)),
        ("2026-10-03", "2027-01-02", .days(91)),
        ("2026-10-03", "2027-01-03", .months(3)),
        ("2026-10-03", "2027-02-02", .months(3)),
        ("2026-10-03", "2028-10-03", .months(24)),
    ])
    func agingIsInDaysAndFromThreeMonthsOnInMonths(
        made: String,
        opened: String,
        expected: Aging
    ) throws {
        #expect(try aging(from: made, to: opened) == expected)
    }

    @Test func aLeapDayIsADayAndAnAgeCountedFromOneIsWhole() throws {
        #expect(try aging(from: "2028-02-28", to: "2028-03-01") == .days(2))
        #expect(try aging(from: "2027-02-28", to: "2027-03-01") == .days(1))
        #expect(try aging(from: "2028-02-29", to: "2028-05-28") == .days(89))
        #expect(try aging(from: "2028-02-29", to: "2028-05-29") == .months(3))
        #expect(try aging(from: "2028-02-29", to: "2029-02-27") == .months(11))
        #expect(try aging(from: "2028-02-29", to: "2029-03-01") == .months(12))
    }

    @Test func anUnopenedBatchAgesUntilToday() throws {
        #expect(try aging(from: "2026-10-03", to: nil, today: "2026-10-04") == .days(1))
        #expect(try aging(from: "2026-10-03", to: nil, today: "2026-10-03") == .lessThanADay)
    }

    @Test func datesThatContradictEachOtherGiveNoAge() throws {
        #expect(try aging(from: "2026-10-03", to: "2026-10-02") == .openedBeforeMade)
        #expect(
            try aging(from: "2026-10-03", to: "2026-10-01", today: "2026-10-02")
                == .openedBeforeMade
        )
    }

    @Test func aDateStillToComeAddsNothingToTheAge() throws {
        let today = "2026-10-05"
        #expect(try aging(from: "2026-10-06", to: nil, today: today) == .notMadeYet)
        #expect(try aging(from: "2026-10-06", to: "2026-10-09", today: today) == .notMadeYet)
        // Made two days ago, and to be opened next week.
        #expect(try aging(from: "2026-10-03", to: "2026-10-12", today: today) == .days(2))
    }
}
