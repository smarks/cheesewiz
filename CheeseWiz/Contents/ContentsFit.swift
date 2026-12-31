import CheeseWizCore
import SwiftUI

/// How Contents fills the width there is.
struct ContentsFit: Equatable {
    enum Bar {
        /// The title, the search field and the choices in one line.
        case oneLine
        /// One under the other, as on an iPhone.
        case stacked
        /// The search field alone, or the bar would cover the page, as in large text and on an
        /// iPhone on its side. The others scroll with it.
        case fieldOnly
    }

    /// Room for a name of usual length, dots and five stars.
    private static let leastColumnWidth: CGFloat = 340
    /// What the bar takes in one line with the longest choices, at the usual text size.
    private static let oneLineWidth: CGFloat = 690
    /// The same where the menus also say what they are about.
    private static let wideLineWidth: CGFloat = 790

    let bar: Bar
    /// Whether the menus say what they are about, and not only what is chosen.
    let namesMenus: Bool
    let columnCount: Int

    /// `width` is the window's, `isLow` whether it has little height, and `textScale` how much
    /// larger than usual the text is.
    init(
        width: CGFloat, isLow: Bool, spacing: Theme.Spacing, typeSize: DynamicTypeSize,
        textScale: CGFloat
    ) {
        let room = spacing.widePageRoom(in: width)
        if typeSize.isAccessibilitySize {
            bar = .fieldOnly
            namesMenus = true
        } else {
            bar =
                if room >= Self.oneLineWidth * textScale { .oneLine } else if isLow { .fieldOnly }
                else { .stacked }
            namesMenus = room >= Self.wideLineWidth * textScale
        }
        columnCount = Columns.count(in: room, ofAtLeast: Self.leastColumnWidth, at: typeSize)
    }
}
