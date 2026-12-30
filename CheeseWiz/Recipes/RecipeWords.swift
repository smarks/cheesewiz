import CheeseWizCore
import Foundation

extension Recipe {
    /// The name, or words to stand in for one not given yet.
    var displayName: String {
        hasNameToShow ? name : String(localized: .contentsRecipeUnnamed)
    }
}

extension RecipeKind {
    /// As it stands beside the name of a recipe.
    var word: LocalizedStringResource {
        switch self {
        case .dish: .contentsRecipeDish
        case .make: .contentsRecipeMake
        }
    }

    /// As one of the kinds to choose from.
    var title: LocalizedStringResource {
        switch self {
        case .dish: .recipeKindDish
        case .make: .recipeKindMake
        }
    }
}

extension RecipeFilter {
    var title: LocalizedStringResource {
        switch self {
        case .all: .recipesFilterAll
        case .dishes: .recipesFilterDishes
        case .makes: .recipesFilterMakes
        }
    }

    /// In place of the recipes when it shows none.
    var emptyWords: LocalizedStringResource {
        switch self {
        case .all: .recipesNone
        case .dishes: .recipesNoneDishes
        case .makes: .recipesNoneMakes
        }
    }
}

extension RecipeOrder {
    var title: LocalizedStringResource {
        switch self {
        case .name: .recipesOrderName
        case .dateAdded: .recipesOrderDate
        case .kind: .recipesOrderKind
        }
    }
}
