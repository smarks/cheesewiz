import CoreGraphics
import Foundation
import PDFKit
import Testing

/// A PDF read back: its text, page by page, and where its photos landed.
struct PrintedDocument {
    struct PlacedImage {
        let page: Int
        /// In points, from the bottom left of the page.
        let area: CGRect
        let pixels: CGSize
        /// The bytes in the file, which are a JPEG.
        let data: Data
    }

    let data: Data
    let document: PDFDocument
    let images: [PlacedImage]

    init(_ data: Data) throws {
        self.data = data
        let document = try #require(PDFDocument(data: data))
        self.document = document
        images = try (0..<document.pageCount).flatMap { index in
            let page = try #require(document.page(at: index)?.pageRef)
            return try PageScan(page).images.compactMap { area, stream in
                try Self.placedImage(stream, area: area, page: index)
            }
        }
    }

    var pageCount: Int { document.pageCount }
    var allText: String { (0..<pageCount).map(text).joined(separator: "\n") }

    func text(ofPage index: Int) -> String { document.page(at: index)?.string ?? "" }

    func lines(ofPage index: Int) -> [String] {
        text(ofPage: index).split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Where the text of a page lies, line by line.
    func lineAreas(ofPage index: Int) throws -> [CGRect] {
        let page = try #require(document.page(at: index))
        let everything = try #require(page.selection(for: page.bounds(for: .mediaBox)))
        return everything.selectionsByLine().map { $0.bounds(for: page) }
    }

    func fontNames(ofPage index: Int) throws -> Set<String> {
        let dictionary = try #require(document.page(at: index)?.pageRef?.dictionary)
        var resources: CGPDFDictionaryRef?
        var fonts: CGPDFDictionaryRef?
        CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources)
        CGPDFDictionaryGetDictionary(try #require(resources), "Font", &fonts)
        var names = Set<String>()
        CGPDFDictionaryApplyBlock(
            try #require(fonts),
            { _, object, _ in
                var font: CGPDFDictionaryRef?
                var name: UnsafePointer<CChar>?
                if CGPDFObjectGetValue(object, .dictionary, &font), let font,
                    CGPDFDictionaryGetName(font, "BaseFont", &name), let name
                {
                    // Before the plus sign is a mark of which letters are in the file.
                    let parts = String(cString: name).split(separator: "+")
                    names.formUnion(parts.suffix(1).map(String.init))
                }
                return true
            },
            nil
        )
        return names
    }

    /// Where a text lies that is on the page once, or first of all.
    func area(of text: String, onPage index: Int) throws -> CGRect {
        let page = try #require(document.page(at: index))
        return try selection(of: text, on: page).bounds(for: page)
    }

    func fontSize(of text: String, onPage index: Int) throws -> CGFloat {
        let page = try #require(document.page(at: index))
        let attributes = try selection(of: text, on: page).attributedString?
            .attributes(at: 0, effectiveRange: nil)
        #if canImport(UIKit)
            let font = attributes?[.font] as? UIFont
        #else
            let font = attributes?[.font] as? NSFont
        #endif
        return try #require(font).pointSize
    }

    private func selection(of text: String, on page: PDFPage) throws -> PDFSelection {
        let found = document.findString(text, withOptions: .literal)
        return try #require(found.first { $0.pages.contains(page) }, "\(text)")
    }

    /// The red, green and blue of one point of a page, each from 0 to 255.
    func color(ofPage index: Int, at point: CGPoint) throws -> [UInt8] {
        let area = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        return try #require(pixels(ofPage: index, in: area, scale: 1).first)
    }

    /// How far the lightest and the darkest pixel are apart, by the measure of WCAG 2.1.
    func contrast(ofPage index: Int, in area: CGRect) throws -> Double {
        // Large enough for the strokes of small letters to fill a pixel.
        let luminances = try pixels(ofPage: index, in: area, scale: 6).map { pixel in
            let linear = pixel.map { channel in
                let share = Double(channel) / 255
                return share <= 0.04045 ? share / 12.92 : pow((share + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let darkest = try #require(luminances.min())
        let lightest = try #require(luminances.max())
        return (lightest + 0.05) / (darkest + 0.05)
    }

    private func pixels(ofPage index: Int, in area: CGRect, scale: CGFloat) throws -> [[UInt8]] {
        let page = try #require(document.page(at: index))
        let context = try SharingFixtures.bitmap(
            width: Int(area.width * scale),
            height: Int(area.height * scale)
        )
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        page.draw(with: .mediaBox, to: context)
        let bytes = try #require(context.data)
        return (0..<context.height).flatMap { row in
            (0..<context.width).map { column in
                let start = row * context.bytesPerRow + column * 4
                return (0..<3).map { bytes.load(fromByteOffset: start + $0, as: UInt8.self) }
            }
        }
    }

    /// `nil` for an emoji, which is an image too, but is not stored as a JPEG.
    private static func placedImage(
        _ stream: CGPDFStreamRef,
        area: CGRect,
        page: Int
    ) throws -> PlacedImage? {
        let dictionary = try #require(CGPDFStreamGetDictionary(stream))
        var width: CGPDFInteger = 0
        var height: CGPDFInteger = 0
        CGPDFDictionaryGetInteger(dictionary, "Width", &width)
        CGPDFDictionaryGetInteger(dictionary, "Height", &height)
        var format = CGPDFDataFormat.raw
        let data = try #require(CGPDFStreamCopyData(stream, &format))
        guard format == .jpegEncoded else { return nil }
        return PlacedImage(
            page: page,
            area: area,
            pixels: CGSize(width: width, height: height),
            data: data as Data
        )
    }
}

/// Follows a page's drawing commands as far as is needed to know where its images are.
private final class PageScan {
    private(set) var images: [(area: CGRect, stream: CGPDFStreamRef)] = []
    private var transform = CGAffineTransform.identity
    private var saved: [CGAffineTransform] = []

    init(_ page: CGPDFPage) throws {
        let content = CGPDFContentStreamCreateWithPage(page)
        let operators = try #require(CGPDFOperatorTableCreate())
        CGPDFOperatorTableSetCallback(operators, "q") { _, scan in
            PageScan.from(scan).save()
        }
        CGPDFOperatorTableSetCallback(operators, "Q") { _, scan in
            PageScan.from(scan).restore()
        }
        CGPDFOperatorTableSetCallback(operators, "cm") { scanner, scan in
            PageScan.from(scan).concatenate(scanner)
        }
        CGPDFOperatorTableSetCallback(operators, "Do") { scanner, scan in
            PageScan.from(scan).place(scanner)
        }
        let scanner = CGPDFScannerCreate(
            content,
            operators,
            Unmanaged.passUnretained(self).toOpaque()
        )
        try #require(CGPDFScannerScan(scanner))
        CGPDFScannerRelease(scanner)
        CGPDFOperatorTableRelease(operators)
        CGPDFContentStreamRelease(content)
    }

    private static func from(_ pointer: UnsafeMutableRawPointer?) -> PageScan {
        guard let pointer else { preconditionFailure("The scanner was given the scan.") }
        return Unmanaged<PageScan>.fromOpaque(pointer).takeUnretainedValue()
    }

    private func save() { saved.append(transform) }

    private func restore() { transform = saved.popLast() ?? .identity }

    private func concatenate(_ scanner: CGPDFScannerRef) {
        // The last number comes off the stack first.
        var numbers = [CGFloat](repeating: 0, count: 6)
        for index in numbers.indices.reversed() {
            CGPDFScannerPopNumber(scanner, &numbers[index])
        }
        let added = CGAffineTransform(
            a: numbers[0],
            b: numbers[1],
            c: numbers[2],
            d: numbers[3],
            tx: numbers[4],
            ty: numbers[5]
        )
        transform = added.concatenating(transform)
    }

    private func place(_ scanner: CGPDFScannerRef) {
        var name: UnsafePointer<CChar>?
        guard CGPDFScannerPopName(scanner, &name), let name,
            let object = CGPDFContentStreamGetResource(
                CGPDFScannerGetContentStream(scanner),
                "XObject",
                name
            )
        else { return }
        var stream: CGPDFStreamRef?
        var kind: UnsafePointer<CChar>?
        guard CGPDFObjectGetValue(object, .stream, &stream), let stream,
            let dictionary = CGPDFStreamGetDictionary(stream),
            CGPDFDictionaryGetName(dictionary, "Subtype", &kind), let kind,
            String(cString: kind) == "Image"
        else { return }
        // An image fills the unit square.
        let area = CGRect(x: 0, y: 0, width: 1, height: 1).applying(transform)
        images.append((area, stream))
    }
}
