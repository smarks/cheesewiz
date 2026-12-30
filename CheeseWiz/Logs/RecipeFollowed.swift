import CheeseWizCore
import SwiftUI

/// The recipe a batch followed, as its screens show it.
enum RecipeFollowed {
    case none
    case inBook(Recipe)
    /// It is out of the book, and the batch follows it again if it is restored.
    case inDeleted(Recipe)

    init(by batch: Batch, in snapshot: BookSnapshot) {
        if let recipe = snapshot.recipe(followedBy: batch) {
            self = .inBook(recipe)
        } else if let recipe = snapshot.deletedRecipe(followedBy: batch) {
            self = .inDeleted(recipe)
        } else {
            self = .none
        }
    }

    /// Nil for a batch that followed none.
    var name: String? {
        switch self {
        case .none: nil
        case .inBook(let recipe): recipe.displayName
        case .inDeleted(let recipe): String(localized: .batchRecipeDeleted(recipe.displayName))
        }
    }

    var recipe: Recipe? {
        switch self {
        case .none: nil
        case .inBook(let recipe), .inDeleted(let recipe): recipe
        }
    }
}

/// Chooses the recipe a batch followed, out of the make recipes in the book or none, and
/// leads to it.
struct RecipeFollowedField: View {
    let book: OpenBook
    let batch: Batch
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    var body: some View {
        let followed = RecipeFollowed(by: batch, in: book.snapshot)
        let offered = book.snapshot.makeRecipes
        FlowLayout(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 8) {
            if offered.isEmpty, followed.recipe == nil {
                Text(.batchRecipeNoneToFollow).quietText()
            } else {
                menu(of: offered, followed: followed)
            }
            if case .inBook(let recipe) = followed {
                Button(.batchRecipeOpen) { book.open(.recipe(recipe)) }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("open-recipe")
            }
        }
    }

    private func menu(of offered: [Recipe], followed: RecipeFollowed) -> some View {
        let name = followed.name ?? String(localized: .batchRecipeNone)
        return Menu {
            Picker(selection: choice) {
                Text(.batchRecipeNone).tag(UUID?.none)
                // One that is in Deleted, or that another device has made a dish of.
                if let recipe = followed.recipe, !offered.contains(where: { $0 === recipe }) {
                    Text(name).tag(UUID?.some(recipe.recordIdentifier))
                }
                ForEach(offered, id: \.recordIdentifier) { recipe in
                    Text(recipe.displayName).tag(UUID?.some(recipe.recordIdentifier))
                }
            } label: {
                Text(.batchRecipe)
            }
            .labelsHidden()
            .pickerStyle(.inline)
        } label: {
            // The system's own label for a menu picker does not make room for a second line.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(name).multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .touchTarget()
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .foregroundStyle(theme.colors.accent)
        .accessibilityLabel(Text(.batchRecipe))
        .accessibilityValue(Text(name))
        .accessibilityIdentifier("batch-recipe")
    }

    private var choice: Binding<UUID?> {
        Binding {
            RecipeFollowed(by: batch, in: book.snapshot).recipe?.recordIdentifier
        } set: { chosen in
            let recipe = book.snapshot.makeRecipes.first { $0.recordIdentifier == chosen }
            guard chosen == nil || recipe != nil else { return }
            book.change { try $0.setRecipe(recipe, followedBy: batch) }
        }
    }
}
