import CheeseWizCore
import SwiftUI

/// A cheese that was found: its picture, its name, a bit of its description, and where the
/// words were found.
struct SearchRow: View {
    let book: OpenBook
    let words: SearchWords
    let isPicked: Bool
    let turn: () -> Void
    @Environment(\.theme) private var theme

    private var cheese: Cheese { words.result.cheese }

    var body: some View {
        Button(action: turn) {
            HStack(alignment: .top, spacing: 10) {
                CheesePicture(book: book, cheese: cheese)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cheese.displayName).font(theme.fonts.bodyStrong)
                    if !words.description.isEmpty {
                        Text(words.description).font(theme.fonts.caption).lineLimit(2)
                    }
                    Text(words.matched).quietText()
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .background {
                if isPicked {
                    RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                        .fill(theme.colors.chipFill)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(cheese.displayName))
        .accessibilityValue(Text(spokenFacts.inOneLine))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("search-result")
    }

    private var spokenFacts: [String] {
        [words.description, words.matched].filter { !$0.isEmpty }
    }
}
