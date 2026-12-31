import CheeseWizCore
import SwiftUI

/// How many columns Home has, by the width there is. With three, the ratings have two of them
/// and the other parts stand in the third. With two, the ratings have both and the others
/// stand side by side below. With one, everything stands in one row under the other.
struct HomeArrangement: Equatable {
    /// Room for a picture, a name of usual length and five stars.
    static let leastColumnWidth: CGFloat = 320
    static let columnGap: CGFloat = 28

    let columnCount: Int
    let columnWidth: CGFloat

    /// The text sizes for accessibility need the whole width for one column.
    init(width: CGFloat, typeSize: DynamicTypeSize) {
        let fitting = Int((width + Self.columnGap) / (Self.leastColumnWidth + Self.columnGap))
        columnCount = typeSize.isAccessibilitySize ? 1 : min(max(fitting, 1), 3)
        let gaps = CGFloat(columnCount - 1) * Self.columnGap
        columnWidth = max(width - gaps, 0) / CGFloat(columnCount)
    }

    var ratingColumnCount: Int { min(columnCount, 2) }
}

/// The parts of Home in their places.
struct ArrangedHome<Ratings: View, Others: View>: View {
    let arrangement: HomeArrangement
    @ViewBuilder let ratings: Ratings
    @ViewBuilder let others: Others
    @Environment(\.theme) private var theme

    var body: some View {
        let gap = HomeArrangement.columnGap
        switch arrangement.columnCount {
        case 1:
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                ratings
                others
            }
        case 2:
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                ratings
                HStack(alignment: .top, spacing: gap) { others }
            }
        default:
            HStack(alignment: .top, spacing: gap) {
                ratings
                VStack(alignment: .leading, spacing: theme.spacing.sectionGap) { others }
                    .frame(width: arrangement.columnWidth)
            }
        }
    }
}

/// Entries in columns, one column filled after the other, so that the first are at the top of
/// the first. Each entry is made when it is scrolled to.
struct EntryColumns<Item, ID: Hashable, Entry: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let count: Int
    @ViewBuilder let entry: (Item) -> Entry

    var body: some View {
        let length = (items.count + count - 1) / count
        HStack(alignment: .top, spacing: HomeArrangement.columnGap) {
            ForEach(0..<count, id: \.self) { column in
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(items.dropFirst(column * length).prefix(length), id: id, content: entry)
                }
                // Read whole, one after the other.
                .accessibilityElement(children: .contain)
            }
        }
    }
}
