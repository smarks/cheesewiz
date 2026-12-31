import CheeseWizCore
import SwiftUI

/// One recipe, every part of it edited in place.
struct RecipeScreen: View {
    let book: OpenBook
    let recipe: Recipe

    @FocusState private var focus: RecipeField?
    /// Of a recipe opened without a name, until a field on it has the cursor. It does not ask
    /// again when the reader comes back from its photos.
    @State private var isAwaitingName: Bool
    @State private var question: Question?
    @Environment(\.theme) private var theme

    init(book: OpenBook, recipe: Recipe) {
        self.book = book
        self.recipe = recipe
        _isAwaitingName = State(initialValue: !recipe.hasNameToShow)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                NameField(
                    name: Binding { recipe.name } set: { recipe.rename(to: $0) },
                    prompt: .recipeNamePrompt,
                    field: .name,
                    focus: $focus,
                    identifier: "recipe-name"  // not displayed
                )
                .outlinedWhileEdited(focus == .name)
                .savesAtPauses(in: recipe.name, of: book)
                RecipeKindChoice(book: book, recipe: recipe)
                RecipePhotos(book: book, recipe: recipe)
                RecipeCheeses(book: book, recipe: recipe)
                RecipePart(heading: .recipeIngredients) {
                    TypedText(
                        book: book,
                        text: Binding { recipe.ingredients } set: { recipe.changeIngredients(to: $0) },
                        label: .recipeIngredients,
                        prompt: .recipeIngredientsPrompt,
                        lines: 3...20,
                        field: .ingredients,
                        focus: $focus
                    )
                    .accessibilityIdentifier("recipe-ingredients")
                }
                RecipePart(heading: .recipeSteps) {
                    TypedText(
                        book: book,
                        text: Binding { recipe.steps } set: { recipe.changeSteps(to: $0) },
                        label: .recipeSteps,
                        prompt: .recipeStepsPrompt,
                        lines: 4...20,
                        field: .steps,
                        focus: $focus
                    )
                    .accessibilityIdentifier("recipe-steps")
                }
                PageRule()
                Button(role: .destructive) {
                    question = Question(
                        title: .deleteTitle(recipe.displayName),
                        message: .recipeDeleteMessage,
                        confirm: .deleteConfirm
                    ) {
                        book.delete(recipe)
                    }
                } label: {
                    Text(.recipeDelete).touchTarget()
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.colors.accent)
                .accessibilityIdentifier("delete-recipe")
            }
            .pageColumn()
        }
        .typing(in: $focus, of: book)
        .navigationTitle(Text(recipe.displayName))
        // The page has it, in a field.
        .toolbar(removing: .title)
        .putCursor(in: .name, of: $focus, when: isAwaitingName)
        .onChange(of: focus) { if focus != nil { isAwaitingName = false } }
        .asks($question)
    }
}

private enum RecipeField: TypedField {
    case name
    case ingredients
    case steps

    var label: LocalizedStringResource {
        switch self {
        case .name: .pageNameLabel
        case .ingredients: .recipeIngredients
        case .steps: .recipeSteps
        }
    }
}

/// A heading, and under it a part of the recipe.
struct RecipePart<Content: View>: View {
    let heading: LocalizedStringResource
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            Text(heading).font(theme.fonts.heading).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Dish or make. A make that batches follow stays one, and the page says so.
private struct RecipeKindChoice: View {
    let book: OpenBook
    let recipe: Recipe

    var body: some View {
        let problem = RecipeKind.allCases.lazy.compactMap(problem).first
        VStack(alignment: .leading, spacing: 4) {
            ChoicePills(
                title: .recipeKind,
                choices: RecipeKind.allCases,
                chosen: recipe.kind,
                name: \.title,
                isOffered: { self.problem(withChoosing: $0) == nil }
            ) { kind in
                book.change { try $0.changeKind(of: recipe, to: kind) }
            }
            if let problem {
                Text(problem.reason).quietText().accessibilityIdentifier("recipe-kind-reason")
            }
        }
    }

    private func problem(withChoosing kind: RecipeKind) -> BookError? {
        book.snapshot.problem(withChangingKindOf: recipe, to: kind)
    }
}

/// The picture that stands for the recipe, and all its photos in a row under it.
private struct RecipePhotos: View {
    let book: OpenBook
    let recipe: Recipe
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            Group {
                if let picture = book.snapshot.pagePhotos(of: recipe).defaultPhoto {
                    // Another photo gets a view of its own, and not the last one's picture.
                    PhotoThumbnail(photo: picture).id(picture.recordIdentifier)
                } else {
                    EmptyFrame { Text(.pagePictureNone).quietText() }
                }
            }
            .aspectRatio(2, contentMode: .fit)
            // As large as the picture on a cheese's page is in a wide window.
            .frame(maxWidth: 460)
            .accessibilityIdentifier("recipe-picture")
            PhotoStrip(book: book, owner: .recipe(recipe))
            if !book.snapshot.gallery(of: recipe).isEmpty {
                Button(.recipePhotosAll) { book.open(.photosOfRecipe(recipe)) }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("show-all-photos")
            }
        }
    }
}
