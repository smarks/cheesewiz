import CoreText
import Foundation

/// A text with its look. It is drawn with Core Text and not with SwiftUI, because Core
/// Text records what each glyph stands for. Text that SwiftUI draws into a PDF is copied
/// and searched wrongly: "日" comes back as a different character, and emoji not at all.
struct StyledText {
    /// As much of the text as fits in one place on a page.
    struct Part {
        let frame: CTFrame
        let length: Int
        let height: CGFloat
    }

    /// The first lines of a text: how far down the first one stands, and how far they reach.
    struct Opening {
        var baseline: CGFloat
        var height: CGFloat
    }

    private let attributed: NSAttributedString
    private let framesetter: CTFramesetter

    var string: String { attributed.string }
    var length: Int { attributed.length }

    /// `nil` when there is nothing to read in the text.
    init?(_ text: String, as role: PaperStyle.TextRole, in style: PaperStyle) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let attributed = NSMutableAttributedString(
            string: trimmed,
            attributes: style.attributes(for: role)
        )
        Self.chooseFonts(for: role, of: style, in: attributed)
        self.attributed = attributed
        framesetter = Self.framesetter(for: attributed)
    }

    /// The part that starts at `start` and fills `area`, which is in the PDF's coordinates.
    func part(from start: Int, filling area: CGRect) -> Part {
        // A range with no length goes on to the end of the text.
        let frame = frame(of: CFRange(location: start, length: 0), filling: area)
        return Part(
            frame: frame,
            length: CTFrameGetVisibleStringRange(frame).length,
            height: Self.lines(in: frame, height: area.height).last?.bottom ?? 0
        )
    }

    func height(width: CGFloat, atMost limit: CGFloat) -> CGFloat {
        part(from: 0, filling: CGRect(x: 0, y: 0, width: width, height: limit)).height
    }

    /// Sets the first lines only, since the rest of a long text can fill many pages.
    func opening(width: CGFloat, atMost limit: CGFloat) -> Opening {
        let typesetter = CTFramesetterGetTypesetter(framesetter)
        var end = 0
        for _ in 0..<PageLayout.linesKeptWithHeading where end < length {
            end += CTTypesetterSuggestLineBreak(typesetter, end, width)
        }
        let area = CGRect(x: 0, y: 0, width: width, height: limit)
        let frame = frame(of: CFRange(location: 0, length: end), filling: area)
        let lines = Self.lines(in: frame, height: limit)
        return Opening(baseline: lines.first?.baseline ?? 0, height: lines.last?.bottom ?? 0)
    }

    private func frame(of range: CFRange, filling area: CGRect) -> CTFrame {
        CTFramesetterCreateFrame(framesetter, range, CGPath(rect: area, transform: nil), nil)
    }

    /// The whole text on one line, or `nil` when it does not fit on one.
    func singleLine(width: CGFloat) -> (line: CTLine, size: CGSize, ascent: CGFloat)? {
        guard attributed.string.rangeOfCharacter(from: .newlines) == nil else { return nil }
        let line = CTLineCreateWithAttributedString(attributed)
        let bounds = Self.bounds(of: line)
        guard bounds.width <= width else { return nil }
        let size = CGSize(width: bounds.width, height: bounds.ascent + bounds.descent)
        return (line, size, bounds.ascent)
    }

    /// The text on one line, ending in an ellipsis when it does not fit.
    func truncatedLine(width: CGFloat) -> (line: CTLine, width: CGFloat)? {
        let ellipsis = NSAttributedString(
            string: "…",
            attributes: attributed.attributes(at: 0, effectiveRange: nil)
        )
        return CTLineCreateTruncatedLine(
            CTLineCreateWithAttributedString(attributed),
            width,
            .end,
            CTLineCreateWithAttributedString(ellipsis)
        ).map { ($0, Self.bounds(of: $0).width) }
    }

    /// Past 10,240 characters Core Text stops joining what belongs together, such as Arabic
    /// letters and the parts of some emoji, unless it is told to take the time.
    private static func framesetter(for text: NSAttributedString) -> CTFramesetter {
        let options = [kCTTypesetterOptionAllowUnboundedLayout: true] as CFDictionary
        guard let typesetter = CTTypesetterCreateWithAttributedStringAndOptions(text, options)
        else { return CTFramesetterCreateWithAttributedString(text) }
        return CTFramesetterCreateWithTypesetter(typesetter)
    }

    /// Core Text finds a font for letters that the theme's font lacks, but needs help twice.
    ///
    /// Chinese and Japanese share characters that each writes differently. On a device
    /// set to English the Chinese form is drawn unless the text says it is Japanese,
    /// which its kana give away. The ends of all lines have to say so too, or Core Text
    /// drops the empty lines between the other paragraphs.
    ///
    /// For Arabic, Thai and Devanagari it takes the system's own fonts, which look right
    /// but are copied and searched wrongly. A paragraph gets the one help or the other,
    /// because Core Text pays no heed to the language of a font with its own fallbacks.
    private static func chooseFonts(
        for role: PaperStyle.TextRole,
        of style: PaperStyle,
        in text: NSMutableAttributedString
    ) {
        let string = text.string as NSString
        let whole = NSRange(location: 0, length: string.length)
        let kana = /[\p{Hiragana}\p{Katakana}]/
        let hasKana = text.string.contains(kana)
        func markJapanese(_ range: NSRange) {
            text.addAttribute(.coreText(kCTLanguageAttributeName), value: "ja", range: range)
        }
        lazy var documentFont = style.documentFont(for: role)
        string.enumerateSubstrings(in: whole, options: .byParagraphs) {
            paragraph, range, rangeWithEnd, _ in
            guard let paragraph else { return }
            if hasKana {
                let end = rangeWithEnd.upperBound - range.upperBound
                markJapanese(NSRange(location: range.upperBound, length: end))
            }
            if paragraph.contains(kana) {
                markJapanese(range)
            } else if paragraph.contains(/[\p{Arabic}\p{Thai}\p{Devanagari}]/) {
                text.addAttributes(documentFont, range: range)
            }
        }
    }

    /// How far down the frame each line stands, and how far down it reaches.
    private static func lines(
        in frame: CTFrame,
        height: CGFloat
    ) -> [(baseline: CGFloat, bottom: CGFloat)] {
        guard let lines = CTFrameGetLines(frame) as? [CTLine] else { return [] }
        var baselines = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(), &baselines)
        return zip(lines, baselines).map { line, origin in
            let baseline = height - origin.y
            return (baseline, baseline + bounds(of: line).descent)
        }
    }

    private static func bounds(
        of line: CTLine
    ) -> (width: CGFloat, ascent: CGFloat, descent: CGFloat) {
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        return (width, ascent, descent)
    }
}
