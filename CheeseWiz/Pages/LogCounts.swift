import CheeseWizCore
import SwiftUI

/// How many recipes, tastings and makes the cheese has. Phase 5 of docs/plan.md brings
/// the screens these open, and makes buttons of them.
struct LogCounts: View {
    let book: OpenBook
    let cheese: Cheese

    var body: some View {
        FlowLayout(spacing: 18) {
            Text(.countRecipes(book.snapshot.recipes(of: cheese).count))
                .accessibilityIdentifier("recipe-count")
            Text(.countTastings(book.snapshot.tastings(of: cheese).count))
                .accessibilityIdentifier("tasting-count")
            Text(.countMakes(book.snapshot.batches(of: cheese).count))
                .accessibilityIdentifier("make-count")
        }
    }
}
