import CheeseWizCore
import SwiftUI

/// How many columns Home has, by the width there is. With three, the ratings have two of them
/// and the other parts stand in the third. With two, the ratings have both and the others
/// stand side by side below. With one, everything stands in one row under the other.
struct HomeArrangement: Equatable {
    /// Room for a picture, a name of usual length and five stars.
    static let leastColumnWidth: CGFloat = 320

    let columnCount: Int
    let columnWidth: CGFloat

    init(width: CGFloat, typeSize: DynamicTypeSize) {
        let fitting = Columns.count(in: width, ofAtLeast: Self.leastColumnWidth, at: typeSize)
        columnCount = min(fitting, 3)
        let gaps = CGFloat(columnCount - 1) * Columns.gap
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
        let gap = Columns.gap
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
