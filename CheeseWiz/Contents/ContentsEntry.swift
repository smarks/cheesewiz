import CheeseWizCore
import SwiftUI

/// A cheese in Contents: its name, its marks, and its regions at the right edge.
struct CheeseEntry: View {
    let row: ContentsRow
    let regions: [String]
    /// The page the reader came from, which is in bold.
    let isLastPage: Bool
    let turn: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ContentsEntry(edge: regions.inOneLine, open: turn) {
            Text(row.cheese.displayName)
                .font(isLastPage ? theme.fonts.bodyStrong : theme.fonts.body)
            if row.isTasted { ContentsMark.tasted }
            if row.isMade { ContentsMark.made }
        }
        .accessibilityLabel(Text(row.cheese.displayName))
        .accessibilityValue(Text(spokenFacts.inOneLine))
        .accessibilityIdentifier("contents-entry")
    }

    private var spokenFacts: [String] {
        var facts = regions
        if row.isTasted { facts.append(String(localized: .contentsTasted)) }
        if row.isMade { facts.append(String(localized: .contentsMade)) }
        if isLastPage { facts.append(String(localized: .contentsLastPage)) }
        return facts
    }
}

/// A recipe in Contents: its name, its kind, and its cheeses at the right edge.
struct RecipeEntry: View {
    let recipe: Recipe
    let cheeses: [Cheese]
    let open: () -> Void

    var body: some View {
        let names = cheeses.map(\.displayName)
        ContentsEntry(edge: names.inOneLine, open: open) {
            Text(recipe.displayName)
            if let kind = recipe.kind { Text(kind.word).quietText() }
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

/// One line of Contents, with dots leading from the name to what stands at the right edge.
/// At the text sizes for accessibility that goes under the name instead.
private struct ContentsEntry<Name: View>: View {
    let edge: String
    let open: () -> Void
    @ViewBuilder let name: Name
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: open) {
            line
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .touchTarget()
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var line: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                FlowLayout { name }
                if !edge.isEmpty { Text(edge).quietText() }
            }
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                HStack(alignment: .lastTextBaseline, spacing: 5) { name }
                    .multilineTextAlignment(.leading)
                    .layoutPriority(1)
                if !edge.isEmpty {
                    DottedLeader()
                    Text(edge).quietText().multilineTextAlignment(.trailing).layoutPriority(1)
                }
            }
        }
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

/// A mark beside a cheese. The entry says it for VoiceOver, and the foot of Contents
/// explains it.
struct ContentsMark: View {
    static let tasted = ContentsMark(systemName: "circle.fill")
    static let made = ContentsMark(systemName: "triangle.fill")

    private let systemName: String

    var body: some View {
        Image(systemName: systemName).imageScale(.small).quietText().accessibilityHidden(true)
    }
}

private struct DottedLeader: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Line()
            .stroke(
                theme.colors.outline,
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 5])
            )
            .frame(minWidth: 12)
            .frame(height: 1.5)
            .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
