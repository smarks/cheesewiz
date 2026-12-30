import CheeseWizCore
import SwiftUI

/// The bar at the foot of a cheese's recipes: plus and Select, or minus and Done while the
/// reader is choosing.
struct RecipesBar: View {
    let book: OpenBook
    let cheese: Cheese
    /// Whether any is shown, to choose from.
    let hasRecipes: Bool
    let chosen: Recipe?
    @Binding var isChoosing: Bool
    @Binding var question: TakingOff?
    @State private var offer: Offer<Recipe>?
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PageRule()
            Group {
                if isChoosing { Text(state).quietText().accessibilityIdentifier("recipes-state") }
                FlowLayout(spacing: 8) {
                    if isChoosing {
                        minus
                    } else {
                        plus
                    }
                    if hasRecipes {
                        Button(isChoosing ? .recipesSelectDone : .recipesSelect) {
                            isChoosing.toggle()
                        }
                        .accessibilityIdentifier("select-recipes")
                    }
                }
                .buttonStyle(PillButtonStyle())
            }
            .padding(.horizontal, theme.spacing.pageMargin.width)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
        .background(theme.colors.paper)
    }

    /// What is chosen, or why minus is disabled.
    private var state: LocalizedStringResource {
        chosen.map { .recipesRemoveChosen($0.displayName) } ?? .recipesRemoveChooseFirst
    }

    private var minus: some View {
        Button {
            if let chosen { question = TakingOff(chosen, in: book.snapshot) }
        } label: {
            ZStack {
                // As high as the plus that stands here otherwise.
                Image(systemName: "plus").hidden()
                Label(.recipesRemove, systemImage: "minus").labelStyle(.iconOnly)
            }
        }
        .disabled(chosen == nil)
        .accessibilityHint(chosen == nil ? Text(state) : Text(verbatim: ""))
        .accessibilityIdentifier("remove-recipe")
    }

    private var plus: some View {
        let snapshot = book.snapshot
        let hasOthers = snapshot.recipes.count > snapshot.recipes(of: cheese).count
        return Menu {
            Button(.recipesAddDish) { book.addRecipe(.dish, to: cheese) }
            Button(.recipesAddMake) { book.addRecipe(.make, to: cheese) }
            Button(hasOthers ? .recipesAddLink : .recipesAddLinkNone) {
                offer = Offer(records: book.snapshot.recipes(notOf: cheese))
            }
            .disabled(!hasOthers)
        } label: {
            Label(.recipesAdd, systemImage: "plus").labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .accessibilityIdentifier("add-recipe")
        .popover(item: $offer) { offer in
            TickPicker(
                book: book,
                title: .recipesLinkTitle,
                offered: offer.records,
                name: \.displayName,
                detail: { $0.kind?.word },
                ticked: { book.snapshot.recipes(of: cheese) },
                toggle: { book.toggle($0, on: cheese) }
            )
        }
    }
}

/// The question of what to do with a recipe that is to go from a cheese. It holds the words
/// about it as they were when it was asked, since it still shows while the answer is
/// carried out.
struct TakingOff {
    let recipe: Recipe
    let title: LocalizedStringResource
    let message: LocalizedStringResource

    init(_ recipe: Recipe, in snapshot: BookSnapshot) {
        self.recipe = recipe
        title = .recipesRemoveTitle(recipe.displayName)
        message = .recipesRemoveMessage(snapshot.cheeses(of: recipe).count)
    }
}

extension View {
    /// Asks whether to take a recipe off a cheese or to delete it, and does what is
    /// answered. `whenAnswered` is not called for Cancel.
    func asksWhatToDo(
        with question: Binding<TakingOff?>,
        on cheese: Cheese,
        in book: OpenBook,
        whenAnswered: @escaping () -> Void
    ) -> some View {
        alert(
            Text(question.wrappedValue?.title ?? .recipesRemove),
            isPresented: Binding {
                question.wrappedValue != nil
            } set: { isPresented in
                if !isPresented { question.wrappedValue = nil }
            },
            presenting: question.wrappedValue
        ) { asked in
            Button(.recipesRemoveTakeOff) {
                whenAnswered()
                book.change { try $0.unlink(asked.recipe, from: cheese) }
            }
            Button(.deleteConfirm, role: .destructive) {
                whenAnswered()
                book.delete(asked.recipe)
            }
            Button(.cancel, role: .cancel) {}
        } message: { asked in
            Text(asked.message)
        }
    }
}
