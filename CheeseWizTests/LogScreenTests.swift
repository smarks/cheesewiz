import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// What the screens of the logs do and say, without drawing them.
@MainActor
struct LogScreenTests {
    @Test func theAverageOnThePageFollowsEveryChangeToATasting() throws {
        let log = try LogFixture()
        func summary() -> LogSummary { LogSummary(of: log.cheese, in: log.book.snapshot) }
        #expect(summary().averageRating?.stars == 4)

        let added = try #require(log.book.change { try $0.addTasting(to: log.cheese) })
        #expect(log.book.snapshot.tastings(of: log.cheese).first === added)
        #expect(summary().tastingCount == 3)
        #expect(summary().averageRating?.stars == 4)

        let rating = log.book.binding(to: \.rating, of: added)
        rating.wrappedValue = .one
        #expect(!log.book.hasUnsavedEdits, "a star is saved as soon as it is pressed")
        #expect(summary().averageRating?.stars == 3)
        rating.wrappedValue = .four
        #expect(summary().averageRating?.stars == 4)
        rating.wrappedValue = nil
        #expect(summary().averageRating?.stars == 4)

        log.book.change { try $0.delete(log.tasting) }
        #expect(summary().tastingCount == 2)
        #expect(summary().averageRating?.stars == 3)
    }

    @Test func anotherDateMovesATastingToItsPlaceInTheList() throws {
        let log = try LogFixture()
        log.book.binding(to: \.day, of: log.tasting).wrappedValue = LogFixture.daysAgo(200)
        #expect(log.book.snapshot.tastings(of: log.cheese).last === log.tasting)
    }

    @Test func theStarsStepFromNotRatedToFiveAndBack() {
        var rating: StarRating?
        var steps: [Int?] = []
        for _ in 0..<6 {
            rating = rating.oneHigher
            steps.append(rating?.rawValue)
        }
        for _ in 0..<6 {
            rating = rating.oneLower
            steps.append(rating?.rawValue)
        }
        #expect(steps == [1, 2, 3, 4, 5, 5, 4, 3, 2, 1, nil, nil])
    }

    @Test func aBatchNamesTheRecipeItFollowedAndSaysWhenItIsInDeleted() throws {
        let log = try LogFixture()
        func followed() -> RecipeFollowed { RecipeFollowed(by: log.batch, in: log.book.snapshot) }
        #expect(followed().name == "Alpine tomme")

        log.book.change { _ in log.recipe.rename(to: " ") }
        #expect(followed().name == "Unnamed recipe")
        log.book.change { _ in log.recipe.rename(to: "Alpine tomme") }

        log.book.change { try $0.delete(log.recipe) }
        #expect(followed().name == "Alpine tomme (in Deleted)")
        log.book.change { try $0.restore(log.recipe) }
        #expect(followed().name == "Alpine tomme")

        log.book.change { try $0.setRecipe(nil, followedBy: log.batch) }
        #expect(followed().name == nil)
    }

    @Test(arguments: [
        (0, nil, "Less than a day"),
        (1, nil, "1 day"),
        (78, nil, "78 days"),
        (200, nil, "6 months"),
        (2, 1, "1 day, opened"),
        (20, 30, "The opened date is before the made-on date."),
        // Not opened yet, and so still aging.
        (2, -3, "2 days"),
        (-2, nil, "Not made yet"),
        (-1, -2, "Not made yet"),
        (-2, -1, "The opened date is before the made-on date."),
    ])
    func agingIsSaidInWords(madeDaysAgo: Int, openedDaysAgo: Int?, words: String) throws {
        let log = try LogFixture()
        log.batch.dayMade = LogFixture.daysAgo(madeDaysAgo)
        log.batch.dayOpened = openedDaysAgo.map(LogFixture.daysAgo)
        let said = String(localized: AgingText.words(for: log.batch, today: .today))
        if let opened = log.batch.dayOpened, words.hasSuffix("opened") {
            #expect(said == "\(words) \(opened.formatted())")
        } else {
            #expect(said == words)
        }
    }
}
