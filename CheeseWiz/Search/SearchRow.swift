import CheeseWizCore
import SwiftUI

/// A cheese that was found: its picture, its name, a bit of its description, and where the
/// words were found.
struct SearchRow: View {
    let book: OpenBook
    let words: SearchWords
    let isPicked: Bool
    let turn: () -> Void
    @State private var photo: Photo?
    @ScaledMetric(relativeTo: .caption) private var frameSide: CGFloat = 48
    @Environment(\.theme) private var theme

    private var cheese: Cheese { words.result.cheese }

    var body: some View {
        Button(action: turn) {
            HStack(alignment: .top, spacing: 10) {
                picture
                    .frame(width: min(frameSide, 80), height: min(frameSide, 80))
                    .accessibilityHidden(true)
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
        .onChange(of: ObjectIdentifier(book.reading), initial: true) {
            photo = book.snapshot.pagePhotos(of: cheese).defaultPhoto
        }
    }

    @ViewBuilder private var picture: some View {
        if let photo {
            PhotoThumbnail(photo: photo)
        } else {
            EmptyFrame { Spacer() }
        }
    }

    private var spokenFacts: [String] {
        [words.description, words.matched].filter { !$0.isEmpty }
    }
}
