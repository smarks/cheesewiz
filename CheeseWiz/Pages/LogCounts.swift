import CheeseWizCore
import SwiftUI

/// How many recipes, tastings and makes the cheese has. Each opens its screen.
struct LogCounts: View {
    let book: OpenBook
    let cheese: Cheese

    var body: some View {
        FlowLayout(spacing: 8) {
            Button(.countRecipes(book.snapshot.recipes(of: cheese).count)) {
                book.open(.recipes(cheese))
            }
            .accessibilityIdentifier("recipe-count")
            Button(.countTastings(book.snapshot.tastings(of: cheese).count)) {
                book.open(.tastings(cheese))
            }
            .accessibilityIdentifier("tasting-count")
            Button(.countMakes(book.snapshot.batches(of: cheese).count)) {
                book.open(.makes(cheese))
            }
            .accessibilityIdentifier("make-count")
        }
        .buttonStyle(PillButtonStyle())
    }
}
