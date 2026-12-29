import CoreGraphics
import CoreText

/// One thing drawn on a page, in the PDF's coordinates.
enum PageMark {
    case text(CTFrame)
    case line(CTLine, start: CGPoint)
    case chip(CGRect)
    case rule(CGRect)
    case photo(CGImage, CGRect)
    case missingPhoto(CGRect)
}

/// A page, and a distance down it.
struct PagePosition: Comparable {
    var page: Int
    var top: CGFloat

    static func < (first: Self, second: Self) -> Bool {
        (first.page, first.top) < (second.page, second.top)
    }
}

/// Sets texts, chips and photos one under another, and starts a page whenever one is full.
/// Marks are kept in reading order, which is the order a PDF is copied and spoken in.
struct PageFlow {
    struct PhotoCell {
        let photo: PagePhoto
        let credit: StyledText?
        let caption: StyledText?
    }

    private struct Heading {
        let text: StyledText
        let gap: CGFloat
        let hasRule: Bool
    }

    let layout: PageLayout
    private(set) var pages: [[PageMark]] = [[]]
    private var position: PagePosition
    private var heldHeadings: [Heading] = []

    init(_ layout: PageLayout) {
        self.layout = layout
        position = PagePosition(page: 0, top: layout.bodyTop)
    }

    // MARK: Blocks

    /// A heading waits here until something follows it, so that both land on one page.
    mutating func hold(_ heading: StyledText?, gap: CGFloat, hasRule: Bool = false) {
        guard let heading else { return }
        heldHeadings.append(Heading(text: heading, gap: gap, hasRule: hasRule))
    }

    var waitingHeadings: Int { heldHeadings.count }

    /// Lets go of headings that turned out to have nothing under them.
    mutating func dropHeadings(downTo count: Int) {
        heldHeadings.removeLast(max(0, heldHeadings.count - count))
    }

    /// Places what waits, for the case that nothing follows it.
    mutating func releaseHeadings() throws {
        guard !heldHeadings.isEmpty else { return }
        try makeRoom(for: heightOfHeldHeadings())
        try placeHeldHeadings()
    }

    mutating func startPage() throws {
        try releaseHeadings()
        if position.top > layout.bodyTop { position = try positionAfter(position.page) }
    }

    mutating func add(_ text: StyledText?) throws {
        guard let text else { return }
        let opening = opening(of: text, in: layout.body)
        try addBlock(start: opening.height) { flow, start in
            try flow.place(text, in: flow.layout.body, from: start)
        }
    }

    /// A label with a text to its right.
    mutating func addRow(_ label: StyledText?, _ text: StyledText?) throws {
        guard let text else { return }
        try addRow(label, beside: opening(of: text, in: layout.values)) { flow, start in
            try flow.place(text, in: flow.layout.values, from: start)
        }
    }

    /// A label with chips to its right.
    mutating func addRow(_ label: StyledText?, chips: [StyledText]) throws {
        guard let first = chips.first else { return }
        try addRow(label, beside: opening(ofChip: first)) { flow, start in
            try flow.place(chips, in: flow.layout.values, from: start)
        }
    }

    /// Photos side by side in columns, each with its credit and its caption below it. The
    /// credit is owed, so it is always on the photo's page. A caption is there with it if a
    /// new page would have room for both; a longer one goes on to the next page.
    mutating func addPhotos(_ photos: [PhotoCell], in columns: [PageColumn]) throws {
        let cells = Array(zip(photos, columns))
        func height(of text: StyledText?, in column: PageColumn) -> CGFloat {
            guard let text else { return 0 }
            return PageLayout.lineGap + text.height(width: column.width, atMost: layout.bodyHeight)
        }
        let room = roomOnANewPage
        let start = cells.map { cell, column in
            let credited = cell.photo.size.height + height(of: cell.credit, in: column)
            let captioned = credited + height(of: cell.caption, in: column)
            return captioned <= room ? captioned : credited
        }
        try addBlock(start: start.max() ?? 0) { flow, start in
            var end = start
            for (cell, column) in cells {
                let size = cell.photo.size
                let area = flow.layout.rectangle(
                    left: column.left,
                    top: start.top,
                    width: size.width,
                    height: size.height
                )
                switch cell.photo.content {
                case .image(let image):
                    flow.pages[start.page].append(.photo(image, area))
                case .missing(let label):
                    flow.pages[start.page].append(.missingPhoto(area))
                    flow.place(label, inside: area, onPage: start.page)
                }
                var cellEnd = PagePosition(page: start.page, top: start.top + size.height)
                for text in [cell.credit, cell.caption].compactMap(\.self) {
                    cellEnd.top += PageLayout.lineGap
                    cellEnd = try flow.place(text, in: column, from: cellEnd)
                }
                end = max(end, cellEnd)
            }
            return end
        }
    }

    // MARK: Keeping together

    private func opening(of text: StyledText, in column: PageColumn) -> StyledText.Opening {
        text.opening(width: column.width, atMost: layout.bodyHeight)
    }

    private func opening(ofChip chip: StyledText) -> StyledText.Opening {
        let padding = PageLayout.chipPadding
        guard let text = chip.singleLine(width: layout.values.width - 2 * padding.width) else {
            // Set as a paragraph, like any text.
            return opening(of: chip, in: layout.values)
        }
        return StyledText.Opening(
            baseline: padding.height + text.ascent,
            height: padding.height + text.size.height + padding.height
        )
    }

    /// Places a block under the headings that wait for it, on a page that has room for all
    /// of them together. `start` is the height the block needs to begin.
    private mutating func addBlock(
        start: CGFloat,
        place: (inout PageFlow, PagePosition) throws -> PagePosition
    ) throws {
        try makeRoom(for: heightOfHeldHeadings() + PageLayout.blockGap + start)
        try placeHeldHeadings()
        if position.top > layout.bodyTop { position.top += PageLayout.blockGap }
        // Headings are left alone on their page if no page can hold them and the start: when
        // they fill most of one themselves, or over a photo whose credit does, which
        // takes about 1,200 letters.
        try makeRoom(for: start)
        position = try place(&self, position)
    }

    /// The height a new page has for a block under the headings that wait for it.
    private var roomOnANewPage: CGFloat {
        guard let first = heldHeadings.first else { return layout.bodyHeight }
        // At the top of a page the first of them has no gap above it.
        return layout.bodyHeight - (heightOfHeldHeadings() - first.gap) - PageLayout.blockGap
    }

    /// The label and what is beside it stand on one line, whichever of them is the taller,
    /// and begin on one page.
    private mutating func addRow(
        _ label: StyledText?,
        beside opening: StyledText.Opening,
        place: (inout PageFlow, PagePosition) throws -> PagePosition
    ) throws {
        let labelOpening = label.map { self.opening(of: $0, in: layout.labels) }
        let labelBaseline = labelOpening?.baseline ?? 0
        let belowLabelBaseline = (labelOpening?.height ?? 0) - labelBaseline
        let baseline = max(labelBaseline, opening.baseline)
        let start = baseline + max(belowLabelBaseline, opening.height - opening.baseline)
        try addBlock(start: start) { flow, start in
            var labelEnd = start
            if let label {
                var labelStart = start
                labelStart.top += baseline - labelBaseline
                labelEnd = try flow.place(label, in: flow.layout.labels, from: labelStart)
            }
            var start = start
            start.top += baseline - opening.baseline
            return max(labelEnd, try place(&flow, start))
        }
    }

    /// Goes on to the next page unless this one has that much room or is still empty.
    private mutating func makeRoom(for height: CGFloat) throws {
        if position.top + height > layout.bodyBottom, position.top > layout.bodyTop {
            position = try positionAfter(position.page)
        }
    }

    private func heightOfHeldHeadings() -> CGFloat {
        heldHeadings.reduce(0) { sum, heading in
            sum + heading.gap
                + heading.text.height(width: layout.body.width, atMost: layout.bodyHeight)
                + (heading.hasRule ? PageLayout.lineGap + PageLayout.ruleWidth : 0)
        }
    }

    private mutating func placeHeldHeadings() throws {
        let headings = heldHeadings
        heldHeadings = []
        let column = layout.body
        for heading in headings {
            if position.top > layout.bodyTop { position.top += heading.gap }
            position = try place(heading.text, in: column, from: position)
            if heading.hasRule {
                position.top += PageLayout.lineGap
                let area = layout.rectangle(
                    left: column.left,
                    top: position.top,
                    width: column.width,
                    height: PageLayout.ruleWidth
                )
                pages[position.page].append(.rule(area))
                position.top += PageLayout.ruleWidth
            }
        }
    }

    // MARK: Placing

    private mutating func positionAfter(_ page: Int) throws -> PagePosition {
        try Task.checkCancellation()
        if page + 1 == pages.count { pages.append([]) }
        return PagePosition(page: page + 1, top: layout.bodyTop)
    }

    private mutating func place(
        _ text: StyledText,
        in column: PageColumn,
        from start: PagePosition
    ) throws -> PagePosition {
        var position = start
        var placed = 0
        while true {
            let area = layout.rectangle(
                left: column.left,
                top: position.top,
                width: column.width,
                height: max(0, layout.bodyBottom - position.top)
            )
            let part = text.part(from: placed, filling: area)
            if part.length > 0 {
                pages[position.page].append(.text(part.frame))
                placed += part.length
                position.top += part.height
            } else if position.top <= layout.bodyTop {
                // An empty page has no room for it, and neither will the next.
                throw SharingError.textDoesNotFit
            }
            if placed >= text.length { return position }
            position = try positionAfter(position.page)
        }
    }

    private mutating func place(
        _ chips: [StyledText],
        in column: PageColumn,
        from start: PagePosition
    ) throws -> PagePosition {
        let padding = PageLayout.chipPadding
        var position = start
        var left = column.left
        var rowHeight: CGFloat = 0

        func endRow(_ position: inout PagePosition) {
            if rowHeight > 0 { position.top += rowHeight + PageLayout.chipGap }
            left = column.left
            rowHeight = 0
        }

        for chip in chips {
            guard let text = chip.singleLine(width: column.width - 2 * padding.width) else {
                // Too long for a chip, so it is set as a paragraph.
                endRow(&position)
                position = try place(chip, in: column, from: position)
                position.top += PageLayout.chipGap
                continue
            }
            let width = text.size.width + 2 * padding.width
            let height = text.size.height + 2 * padding.height
            if left + width > column.right { endRow(&position) }
            if position.top + height > layout.bodyBottom {
                // Higher than those before it, which had room, so it sets the row's height.
                position = try positionAfter(position.page)
                left = column.left
            }
            let area = layout.rectangle(
                left: left,
                top: position.top,
                width: width,
                height: height
            )
            let baseline = area.maxY - padding.height - text.ascent
            pages[position.page].append(.chip(area))
            pages[position.page].append(
                .line(text.line, start: CGPoint(x: left + padding.width, y: baseline))
            )
            left += width + PageLayout.chipGap
            rowHeight = max(rowHeight, height)
        }
        endRow(&position)
        position.top -= PageLayout.chipGap
        return position
    }

    /// In the middle of a missing photo's place, or from its top if it needs several lines.
    private mutating func place(_ label: StyledText?, inside area: CGRect, onPage page: Int) {
        guard let label else { return }
        let padding = PageLayout.missingPhotoPadding
        let area = area.insetBy(dx: padding, dy: padding)
        if let text = label.singleLine(width: area.width) {
            let baseline = area.midY + text.size.height / 2 - text.ascent
            let start = CGPoint(x: area.midX - text.size.width / 2, y: baseline)
            pages[page].append(.line(text.line, start: start))
        } else {
            pages[page].append(.text(label.part(from: 0, filling: area).frame))
        }
    }
}
