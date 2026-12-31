import CheeseWizCore
import SwiftUI

/// A cheese on Home: its picture, its name over quiet words, and dots that lead to what stands
/// at the edge.
struct HomeEntry<Edge: View>: View {
    let book: OpenBook
    let cheese: Cheese
    let below: String
    /// What VoiceOver says after the name.
    let spokenFacts: [String]
    let open: () -> Void
    @ViewBuilder let edge: Edge
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.hasRoomForSearchBox) private var isWide

    var body: some View {
        // On a small iPhone five stars at the largest text sizes need the whole width.
        let layout =
            typeSize.isAccessibilitySize && !isWide
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 10))
        EntryButton(open: open) {
            layout {
                CheesePicture(book: book, cheese: cheese)
                VStack(alignment: .leading, spacing: 2) {
                    NameToEdge {
                        Text(cheese.displayName)
                        DottedLeader()
                        edge
                    }
                    if !below.isEmpty { Text(below).quietText() }
                }
            }
        }
        .accessibilityLabel(Text(cheese.displayName))
        .accessibilityValue(Text(spokenFacts.inOneLine))
    }
}

/// A name, dots, and what the dots lead to, on one line. Where the three do not fit, the last
/// goes under the name and there are no dots.
struct NameToEdge: Layout {
    private let gap: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGSize {
        let line = Line(of: subviews, within: proposal.width, gap: gap)
        return CGSize(width: proposal.width ?? line.width, height: line.height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) {
        let line = Line(of: subviews, within: bounds.width, gap: gap)
        let (name, leader, edge) = (subviews[0], subviews[1], subviews[2])
        name.place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + line.nameTop),
            proposal: ProposedViewSize(width: line.name.width, height: line.name.height)
        )
        edge.place(
            at: CGPoint(
                x: line.isWhole ? bounds.maxX - line.edge.width : bounds.minX,
                y: bounds.minY + line.edgeTop
            ),
            proposal: ProposedViewSize(width: line.edge.width, height: line.edge.height)
        )
        let dots = line.isWhole ? bounds.width - line.name.width - line.edge.width - 2 * gap : 0
        leader.place(
            at: CGPoint(x: bounds.minX + line.name.width + gap, y: bounds.minY + line.baseline),
            anchor: .bottomLeading,
            proposal: ProposedViewSize(width: dots, height: nil)
        )
    }

    private struct Line {
        let name: ViewDimensions
        let edge: ViewDimensions
        /// Whether the three stand side by side.
        let isWhole: Bool
        let width: CGFloat
        let height: CGFloat
        /// From the top to the baseline of the name.
        let baseline: CGFloat
        let nameTop: CGFloat
        let edgeTop: CGFloat

        init(of subviews: Subviews, within width: CGFloat?, gap: CGFloat) {
            let (name, edge) = (
                subviews[0].dimensions(in: .unspecified), subviews[2].dimensions(in: .unspecified)
            )
            self.width = name.width + edge.width + 2 * gap + DottedLeader.leastWidth
            isWhole = self.width <= width ?? .infinity
            if isWhole {
                (self.name, self.edge) = (name, edge)
                baseline = max(name[.firstTextBaseline], edge[.firstTextBaseline])
                nameTop = baseline - name[.firstTextBaseline]
                edgeTop = baseline - edge[.firstTextBaseline]
                height = max(nameTop + name.height, edgeTop + edge.height)
            } else {
                let whole = ProposedViewSize(width: width, height: nil)
                self.name = subviews[0].dimensions(in: whole)
                self.edge = subviews[2].dimensions(in: whole)
                baseline = self.name[.firstTextBaseline]
                nameTop = 0
                edgeTop = self.name.height + 2
                height = edgeTop + self.edge.height
            }
        }
    }
}
