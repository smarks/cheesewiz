import CheeseWizCore
import SwiftUI

/// A cheese in Contents: its name, its rating at the right edge, and its regions under the
/// name.
struct CheeseEntry: View {
    let row: ContentsRow
    let regions: [String]
    /// The page the reader came from, which is in bold.
    let isLastPage: Bool
    /// Where a search found the cheese, if not in what the entry shows.
    var matched: String?
    let turn: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ContentsEntry(below: (regions + found).inOneLine, open: turn) {
            Text(row.cheese.displayName)
                .font(isLastPage ? theme.fonts.bodyStrong : theme.fonts.body)
            if row.isMade { ContentsMark.made }
        } edge: {
            if let rating = row.averageRating {
                StarRow(rating: rating).inAList()
            } else if row.isTasted {
                ContentsMark.unrated
            } else {
                Text(.contentsUntasted).quietText()
            }
        }
        .accessibilityLabel(Text(row.cheese.displayName))
        .accessibilityValue(Text(spokenFacts.inOneLine))
        .accessibilityIdentifier("contents-entry")
    }

    private var found: [String] { matched.map { [$0] } ?? [] }

    private var spokenFacts: [String] {
        var facts = regions + [spokenRating]
        if row.isMade { facts.append(String(localized: .contentsMade)) }
        if isLastPage { facts.append(String(localized: .contentsLastPage)) }
        return facts + found
    }

    private var spokenRating: String {
        if let rating = row.averageRating {
            return String(localized: .summaryRating(rating.stars.formatted()))
        }
        return String(localized: row.isTasted ? .contentsUnrated : .contentsUntasted)
    }
}

/// A recipe in Contents: its name and its kind, and its cheeses under the name.
struct RecipeEntry: View {
    let recipe: Recipe
    let cheeses: [Cheese]
    let open: () -> Void

    var body: some View {
        let names = cheeses.map(\.displayName)
        ContentsEntry(below: names.inOneLine, open: open) {
            Text(recipe.displayName)
            if let kind = recipe.kind { Text(kind.word).quietText() }
        } edge: {
        }
        .accessibilityLabel(Text(recipe.displayName))
        .accessibilityValue(Text((kind + names).inOneLine))
        .accessibilityIdentifier("contents-recipe")
    }

    /// Empty for a kind that a later version of the app wrote.
    private var kind: [String] {
        recipe.kind.map { [String(localized: $0.word)] } ?? []
    }
}

/// An entry of Contents: a line with dots leading from the name to what stands at the right
/// edge, and quiet words below. At the text sizes for accessibility what stands at the edge
/// goes under the name instead. With nothing at the edge there are no dots.
private struct ContentsEntry<Name: View, Edge: View>: View {
    let below: String
    let open: () -> Void
    @ViewBuilder let name: Name
    @ViewBuilder let edge: Edge
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        EntryButton(open: open) {
            VStack(alignment: .leading, spacing: 2) {
                if typeSize.isAccessibilitySize {
                    FlowLayout { name }
                    edge
                } else {
                    line
                }
                if !below.isEmpty { Text(below).quietText() }
            }
        }
    }

    private var line: some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 5) { name }.layoutPriority(1)
            if Edge.self != EmptyView.self {
                DottedLeader().frame(minWidth: DottedLeader.leastWidth)
                edge.layoutPriority(1)
            }
        }
    }
}

/// What makes a button of an entry in a list, as wide as its column.
struct EntryButton<Content: View>: View {
    let open: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: open) {
            content
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .touchTarget()
        }
        .buttonStyle(.plain)
    }
}

/// A heading of Contents, over a line.
struct ContentsHeadingLine: View {
    let title: String
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(theme.fonts.heading)
            PageRule()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("contents-heading")
    }
}

/// A mark on a cheese's line. The entry says it for VoiceOver, and the foot of Contents
/// explains it.
struct ContentsMark: View {
    /// Tasted and not rated. It stands where the stars would.
    static let unrated = ContentsMark(systemName: "circle.fill")
    static let made = ContentsMark(systemName: "triangle.fill")

    private let systemName: String

    var body: some View {
        Image(systemName: systemName).imageScale(.small).quietText().accessibilityHidden(true)
    }
}

/// What a mark stands for, where the marks are explained.
struct KeyToMark: View {
    let mark: ContentsMark
    let words: LocalizedStringResource

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            mark
            Text(words)
        }
    }
}

/// The dots from a name to what stands at the edge.
struct DottedLeader: View {
    /// Shorter than this it leads nowhere.
    nonisolated static let leastWidth: CGFloat = 12
    @Environment(\.theme) private var theme

    var body: some View {
        Line()
            .stroke(
                theme.colors.outline,
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 5])
            )
            .frame(height: 1.5)
            .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            // A line of no length would still have its first dot.
            if rect.width <= 0 { return Path() }
            return Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
