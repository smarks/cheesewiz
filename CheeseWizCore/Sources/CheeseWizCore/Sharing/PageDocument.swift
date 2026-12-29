import CoreGraphics
import CoreText
import Foundation
import os

/// Draws finished pages into a PDF, with a footer on each.
struct PageDocument {
    let style: PaperStyle
    let layout: PageLayout
    let title: String
    let footer: String
    let pageNumber: (_ page: Int, _ count: Int) -> String

    func pdf(of pages: [[PageMark]]) throws -> Data {
        let data = NSMutableData()
        var paper = CGRect(origin: .zero, size: layout.paper)
        guard let consumer = CGDataConsumer(data: data),
            let context = CGContext(
                consumer: consumer,
                mediaBox: &paper,
                [kCGPDFContextTitle: title] as CFDictionary
            )
        else { throw SharingError.outOfMemory }

        for (index, marks) in pages.enumerated() {
            try Task.checkCancellation()
            context.beginPDFPage(nil)
            context.setFillColor(style.paper)
            context.fill(paper)
            for mark in marks { draw(mark, in: context) }
            drawFooter(page: index + 1, of: pages.count, in: context)
            context.endPDFPage()
        }
        context.closePDF()
        return Self.withoutProducer(data as Data)
    }

    // MARK: Marks

    private func draw(_ mark: PageMark, in context: CGContext) {
        switch mark {
        case .text(let frame):
            context.textMatrix = .identity
            CTFrameDraw(frame, context)
        case .line(let line, let start):
            draw(line, at: start, in: context)
        case .chip(let area):
            context.setFillColor(style.chipFill)
            context.addPath(rounded(area))
            context.fillPath()
        case .rule(let area):
            context.setFillColor(style.rule)
            context.fill(area)
        case .photo(let image, let area):
            drawFrame(area, in: context) { context.draw(image, in: $0) }
        case .missingPhoto(let area):
            drawFrame(area, in: context) { inside in
                context.setFillColor(style.chipFill)
                context.fill(inside)
            }
        }
    }

    private func drawFrame(
        _ area: CGRect,
        in context: CGContext,
        drawInside: (CGRect) -> Void
    ) {
        let frame = style.shapes.photoFrame
        context.saveGState()
        context.addPath(rounded(area))
        context.clip()
        if frame > 0 {
            context.setFillColor(style.rule)
            context.fill(area)
        }
        drawInside(area.insetBy(dx: frame, dy: frame))
        context.restoreGState()
    }

    private func draw(_ line: CTLine, at start: CGPoint, in context: CGContext) {
        context.textMatrix = .identity
        context.textPosition = start
        CTLineDraw(line, context)
    }

    private func rounded(_ area: CGRect) -> CGPath {
        let radius = min(style.shapes.cornerRadius, area.width / 2, area.height / 2)
        return CGPath(
            roundedRect: area,
            cornerWidth: radius,
            cornerHeight: radius,
            transform: nil
        )
    }

    private func drawFooter(page: Int, of count: Int, in context: CGContext) {
        let column = layout.body
        let baseline = PageLayout.margin
        let number = footerLine(pageNumber(page, count), width: column.width)
        let numberWidth = number?.width ?? 0
        let name = footerLine(
            footer,
            width: column.width - numberWidth - PageLayout.columnGap
        )
        if let name { draw(name.line, at: CGPoint(x: column.left, y: baseline), in: context) }
        if let number {
            let start = CGPoint(x: column.right - numberWidth, y: baseline)
            draw(number.line, at: start, in: context)
        }
    }

    private func footerLine(
        _ text: String,
        width: CGFloat
    ) -> (line: CTLine, width: CGFloat)? {
        let oneLine = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return StyledText(oneLine, as: .caption, in: style)?.truncatedLine(width: width)
    }

    // MARK: Metadata

    /// Quartz signs each PDF with the version and build of the system that made it, and
    /// has no setting against that. The signature is blanked out in place, since a PDF
    /// lists the position of everything in it.
    static func withoutProducer(_ pdf: Data) -> Data {
        // Quartz breaks long lines, so the signature can be on the line after its name.
        let whiteSpace = Data("\0\t\n\u{0C}\r ".utf8)
        guard let key = pdf.range(of: Data("/Producer".utf8), options: .backwards),
            let start = pdf[key.upperBound...].firstIndex(where: { !whiteSpace.contains($0) }),
            pdf[start] == UInt8(ascii: "(")
        else {
            // The system signs in another way now. The reader still gets the file.
            Logger.sharing.fault("A PDF went out with the signature of the system.")
            return pdf
        }
        var pdf = pdf
        var position = start + 1
        while position < pdf.endIndex, pdf[position] != UInt8(ascii: ")") {
            // A backslash and the character after it, such as a parenthesis, belong together.
            let length = pdf[position] == UInt8(ascii: "\\") ? 2 : 1
            for index in position..<min(position + length, pdf.endIndex) {
                pdf[index] = UInt8(ascii: " ")
            }
            position += length
        }
        return pdf
    }
}
