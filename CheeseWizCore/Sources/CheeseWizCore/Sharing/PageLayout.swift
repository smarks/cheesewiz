import CoreGraphics

public enum PaperSize: CaseIterable, Sendable {
    case letter, a4

    /// In points, `PageLayout.pointsPerInch` to the inch.
    public var size: CGSize {
        switch self {
        case .letter: CGSize(width: 612, height: 792)
        case .a4: CGSize(width: 595.28, height: 841.89)
        }
    }
}

/// Every measurement of a page, in points. Heights are measured down from the top edge.
struct PageLayout {
    static let pointsPerInch: CGFloat = 72

    /// Three quarters of an inch. Home printers leave up to about half an inch blank.
    static let margin: CGFloat = 54
    static let footerHeight: CGFloat = 24
    static let ruleWidth: CGFloat = 0.5

    static let sectionGap: CGFloat = 18
    static let blockGap: CGFloat = 8
    static let lineGap: CGFloat = 4

    /// The labels to the left of attributes and dated notes.
    static let labelWidth: CGFloat = 84
    static let columnGap: CGFloat = 12

    static let chipPadding = CGSize(width: 7, height: 3)
    static let chipGap: CGFloat = 5

    static let pictureHeight: CGFloat = 230
    static let photosAcross = 3
    /// The pixels to an inch of paper that photos are reduced to.
    static let photoResolution: CGFloat = 200
    static let photoQuality: CGFloat = 0.7

    /// The shape most cameras give a photo, for one that is missing.
    static let missingPhoto = CGSize(width: 4_000, height: 3_000)
    static let missingPhotoPadding: CGFloat = 12
    static let missingPhotoShrinking: CGFloat = 0.9

    /// How much of a text has to fit under its heading.
    static let linesKeptWithHeading = 2

    let paper: CGSize

    init(_ paperSize: PaperSize) { paper = paperSize.size }

    var bodyTop: CGFloat { Self.margin }
    var bodyBottom: CGFloat { paper.height - Self.margin - Self.footerHeight }
    var bodyHeight: CGFloat { bodyBottom - bodyTop }
    var body: PageColumn {
        PageColumn(left: Self.margin, width: paper.width - 2 * Self.margin)
    }
    var labels: PageColumn { PageColumn(left: body.left, width: Self.labelWidth) }
    var values: PageColumn {
        let left = labels.right + Self.columnGap
        return PageColumn(left: left, width: body.right - left)
    }

    /// The same place in a PDF's own coordinates, which start at the bottom edge.
    func rectangle(left: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: left, y: paper.height - top - height, width: width, height: height)
    }
}

struct PageColumn {
    let left: CGFloat
    let width: CGFloat
    var right: CGFloat { left + width }

    func divided(into count: Int) -> [PageColumn] {
        let gaps = PageLayout.columnGap * CGFloat(count - 1)
        let part = (width - gaps) / CGFloat(count)
        return (0..<count).map { index in
            PageColumn(left: left + (part + PageLayout.columnGap) * CGFloat(index), width: part)
        }
    }
}
