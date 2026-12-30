import CheeseWizCore
import SwiftUI
import Testing

@testable import CheeseWiz

@MainActor
struct SummaryLineTests {
    /// At the largest text a small iPhone has room for the stars and half the numbers.
    @Test func theNumbersAreWholeBesideTheStarsOrBelowThem() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let cheese = try #require(test.book.lastPage)
        try test.records.addTasting(to: cheese).rating = .five
        let summary = LogSummary(of: cheese, in: test.book.snapshot)
        let stars = try size(of: StarRow(rating: #require(summary.averageRating)), within: 1_000)
        let line = SummaryLine(summary: summary)
        let beside = size(of: line, within: 1_000)
        #expect(beside.width > stars.width + 10)

        // One point less than both need, so the numbers would have to break.
        let below = size(of: line, within: beside.width - 1)
        #expect(below.height > beside.height)
        #expect(abs(below.width - stars.width) <= 1)
    }

    private func size(of view: some View, within width: CGFloat) -> CGSize {
        HostingController(rootView: view.font(Theme.notebook.fonts.caption))
            .sizeThatFits(in: CGSize(width: width, height: 1_000))
    }
}
