import SwiftUI

/// Sets its views side by side on one baseline, and starts a new line when one does not
/// fit. A view wider than the whole line is given the line's width to wrap in.
struct FlowLayout: Layout {
    var alignment: HorizontalAlignment = .leading
    var spacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) -> CGSize {
        let lines = lines(of: subviews, within: proposal.width ?? .infinity)
        let height = lines.map(\.height).reduce(0, +) + spacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: lines.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        var top = bounds.minY
        for line in lines(of: subviews, within: bounds.width) {
            var leading = alignment == .trailing ? bounds.maxX - line.width : bounds.minX
            for item in line.items {
                item.view.place(
                    at: CGPoint(x: leading, y: top + line.ascent - item.ascent),
                    proposal: ProposedViewSize(item.size)
                )
                leading += item.size.width + spacing
            }
            top += line.height + spacing
        }
    }

    private struct Item {
        let view: LayoutSubview
        let size: CGSize
        /// From the view's top to the baseline of its first line of text.
        let ascent: CGFloat
    }

    private struct Line {
        var items: [Item] = []
        var width: CGFloat = 0
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var height: CGFloat { ascent + descent }
    }

    private func lines(of subviews: Subviews, within width: CGFloat) -> [Line] {
        var lines: [Line] = []
        for view in subviews {
            let item = item(for: view, within: width)
            // Half a point of slack, for widths that were rounded on the way here.
            if let line = lines.last, line.width + spacing + item.size.width <= width + 0.5 {
                lines[lines.count - 1].width += spacing
            } else {
                lines.append(Line())
            }
            let last = lines.count - 1
            lines[last].items.append(item)
            lines[last].width += item.size.width
            lines[last].ascent = max(lines[last].ascent, item.ascent)
            lines[last].descent = max(lines[last].descent, item.size.height - item.ascent)
        }
        return lines
    }

    private func item(for view: LayoutSubview, within width: CGFloat) -> Item {
        var proposal = ProposedViewSize.unspecified
        if view.sizeThatFits(proposal).width > width { proposal.width = width }
        let dimensions = view.dimensions(in: proposal)
        return Item(
            view: view,
            size: CGSize(width: dimensions.width, height: dimensions.height),
            ascent: dimensions[.firstTextBaseline]
        )
    }
}
