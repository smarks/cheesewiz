import CheeseWizCore
import SwiftUI

/// The recipes of a cheese as tiles. Pressing one opens it, or while the reader is choosing,
/// chooses it for the minus in the bar.
struct RecipesScreen: View {
    let book: OpenBook
    let cheese: Cheese

    @State private var filter = RecipeFilter.all
    @State private var order = RecipeOrder.name
    @State private var isChoosing = false
    @State private var choice: UUID?
    @State private var question: TakingOff?
    @State private var columnCount = 2
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    var body: some View {
        let recipes = book.snapshot.recipes(of: cheese)
        let shown = order.sorted(recipes.filter(filter.shows))
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                Text(.recipesTitle(cheese.displayName))
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page-title")
                if !recipes.isEmpty { arrangement }
                if shown.isEmpty {
                    Text(recipes.isEmpty ? .recipesNone : filter.emptyWords)
                        .quietText()
                        .accessibilityIdentifier("no-recipes")
                }
                grid(of: shown)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.pageMargin.width)
            .padding(.vertical, theme.spacing.pageMargin.height)
        }
        .barAtFoot {
            RecipesBar(
                book: book,
                cheese: cheese,
                hasRecipes: !shown.isEmpty,
                chosen: shown.first { $0.recordIdentifier == choice },
                isChoosing: $isChoosing,
                question: $question
            )
        }
        .onChange(of: isChoosing) { choice = nil }
        // With none left to choose there is no button to end the choosing either.
        .onChange(of: shown.isEmpty) { isChoosing = false }
        .asksWhatToDo(with: $question, on: cheese, in: book) { isChoosing = false }
        .navigationTitle(Text(.recipesTitle(cheese.displayName)))
        // The page has it, in type that grows and with room to wrap.
        .toolbar(removing: .title)
    }

    private var arrangement: some View {
        FlowLayout(spacing: 12) {
            ChoicePills(
                title: .recipesFilter,
                choices: RecipeFilter.allCases,
                chosen: filter,
                name: \.title
            ) { filter = $0 }
            Menu {
                Picker(selection: $order) {
                    ForEach(RecipeOrder.allCases, id: \.self) { Text($0.title) }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.inline)
            } label: {
                Text(.recipesOrder(String(localized: order.title)))
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(PillButtonStyle())
            .accessibilityIdentifier("recipe-order")
        }
    }

    private func grid(of shown: [Recipe]) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
                count: typeSize.isAccessibilitySize ? 1 : columnCount
            ),
            spacing: 14
        ) {
            ForEach(shown, id: \.recordIdentifier) { recipe in
                let isChosen = recipe.recordIdentifier == choice
                Button {
                    press(recipe)
                } label: {
                    RecipeTile(
                        recipe: recipe,
                        picture: book.snapshot.pagePhotos(of: recipe).defaultPhoto,
                        isChosen: isChosen
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(recipe.displayName))
                .accessibilityValue(recipe.kind.map { Text($0.word) } ?? Text(verbatim: ""))
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityIdentifier("recipe-tile")
            }
        }
        .onGeometryChange(for: Int.self) { grid in
            max(2, Int(grid.size.width / 170))
        } action: { count in
            columnCount = count
        }
    }

    private func press(_ recipe: Recipe) {
        if isChoosing {
            choice = choice == recipe.recordIdentifier ? nil : recipe.recordIdentifier
        } else {
            book.open(.recipe(recipe))
        }
    }
}

/// A recipe's picture, or an empty frame, over its name and its kind.
private struct RecipeTile: View {
    let recipe: Recipe
    let picture: Photo?
    let isChosen: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let picture {
                    PhotoThumbnail(photo: picture)
                } else {
                    EmptyFrame { Spacer() }
                }
            }
            .aspectRatio(1.6, contentMode: .fit)
            .overlay {
                RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                    .strokeBorder(theme.colors.accent, lineWidth: isChosen ? 4 : 0)
            }
            .overlay(alignment: .bottomTrailing) {
                if isChosen {
                    Image(systemName: "checkmark")
                        .foregroundStyle(theme.colors.accent)
                        .padding(5)
                        .background(theme.colors.paper, in: .circle)
                        .overlay { Circle().strokeBorder(theme.colors.outline) }
                        .padding(8)
                }
            }
            Text(recipe.displayName).font(theme.fonts.bodyStrong)
            if let kind = recipe.kind { Text(kind.word).quietText() }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
