import CheeseWizCore
import SwiftUI

/// The cheeses a recipe is on, as chips that open their pages, and the picker that adds
/// more or takes some off.
struct RecipeCheeses: View {
    let book: OpenBook
    let recipe: Recipe
    @State private var offer: Offer<Cheese>?
    @Environment(\.theme) private var theme

    var body: some View {
        let cheeses = book.snapshot.cheeses(of: recipe)
        RecipePart(heading: .recipeCheeses) {
            HStack(alignment: .firstTextBaseline, spacing: theme.spacing.gap) {
                FlowLayout {
                    if cheeses.isEmpty { Text(.pageValuesNone).quietText() }
                    ForEach(cheeses) { cheese in
                        Button {
                            book.turn(to: cheese)
                        } label: {
                            Text(cheese.displayName)
                                .multilineTextAlignment(.leading)
                                .padding(.vertical, 3)
                                .padding(.horizontal, 10)
                                .chip()
                                .touchTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text(.recipeCheeseHint))
                        .accessibilityIdentifier("recipe-cheese")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if book.snapshot.cheeses.isEmpty {
                    Text(.recipeCheesesNoneInBook).quietText()
                } else {
                    chooser
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .fieldOutline()
        }
    }

    private var chooser: some View {
        Button {
            offer = Offer(records: book.snapshot.cheesesByName)
        } label: {
            Label(.recipeCheesesChoose, systemImage: "chevron.down")
                .labelStyle(.iconOnly)
                .foregroundStyle(theme.colors.accent)
                .touchTarget()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("choose-cheeses")
        .popover(item: $offer) { offer in
            TickPicker(
                book: book,
                title: .recipeCheesesChoose,
                offered: offer.records,
                name: \.displayName,
                ticked: { book.snapshot.cheeses(of: recipe) },
                toggle: { book.toggle(recipe, on: $0) }
            )
        }
    }
}
