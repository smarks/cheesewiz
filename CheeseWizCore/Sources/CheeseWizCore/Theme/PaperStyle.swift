import CoreText
import SwiftUI

/// What the pages are filled with.
public enum PaperColor: CaseIterable, Sendable {
    /// The theme's paper, for a file that is read on a screen.
    case theme
    /// For a printer, which would otherwise cover the whole sheet with ink.
    case white
}

/// A theme as it is printed: its light colors and its typefaces, in the forms that Core
/// Graphics and Core Text draw with.
struct PaperStyle: Sendable {
    enum TextRole: CaseIterable {
        /// A subheading divides an entry that has a heading of its own.
        case title, heading, subheading, body, caption, chip
    }

    let paper: CGColor
    let ink: CGColor
    let rule: CGColor
    let chipFill: CGColor
    let chipInk: CGColor
    let shapes: Theme.Shapes
    /// Not marked `Sendable` by the SDK, but Core Text documents that font objects can be
    /// used from several threads at once.
    private nonisolated(unsafe) var fonts: [TextRole: CTFont]

    /// On the main actor, because on a Mac SwiftUI looks a system color up there. Asked
    /// from any other thread it waits for the main one, and can wait forever. This does not
    /// rule out every hang: with hundreds of documents being made at once, Core Text has
    /// been seen to hang off the main actor, while it looked for a font to fall back on.
    @MainActor init(_ theme: Theme, paperColor: PaperColor) {
        paper =
            switch paperColor {
            case .theme: Self.printed(theme.colors.paper)
            case .white: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            }
        ink = Self.printed(theme.colors.ink)
        rule = Self.printed(theme.colors.rule)
        chipFill = Self.printed(theme.colors.chipFill)
        chipInk = Self.printed(theme.colors.chipInk)
        shapes = theme.shapes
        var fonts: [TextRole: CTFont] = [:]
        for role in TextRole.allCases {
            fonts[role] = Self.description(of: role, in: theme.fonts)
                .onPaper(size: Self.pointSize(of: role))
        }
        self.fonts = fonts
    }

    func withFonts(scaledBy scale: CGFloat) -> PaperStyle {
        var style = self
        style.fonts = fonts.mapValues { font in
            CTFontCreateCopyWithAttributes(font, CTFontGetSize(font) * scale, nil, nil)
        }
        return style
    }

    func attributes(for role: TextRole) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            .coreText(kCTForegroundColorAttributeName): role == .chip ? chipInk : ink,
            .coreText(kCTParagraphStyleAttributeName): Self.startingAtTheLeft(),
        ]
        attributes[.coreText(kCTFontAttributeName)] = fonts[role]
        return attributes
    }

    /// Where the page itself starts, and where SwiftUI starts every line on the screen. Core
    /// Text would set an Arabic heading at the right edge, away from what it stands over.
    private static func startingAtTheLeft() -> CTParagraphStyle {
        var alignment = CTTextAlignment.left
        return withUnsafePointer(to: &alignment) { pointer in
            let setting = CTParagraphStyleSetting(
                spec: .alignment,
                valueSize: MemoryLayout<CTTextAlignment>.size,
                value: pointer
            )
            return CTParagraphStyleCreate([setting], 1)
        }
    }

    /// The font with document fonts to fall back on, for scripts that would otherwise be set
    /// in the system's own fonts, whose letters a PDF does not give back.
    func documentFont(for role: TextRole) -> [NSAttributedString.Key: Any] {
        guard let font = fonts[role] else { return [:] }
        let families = ["Geeza Pro", "Thonburi", "Kohinoor Devanagari"].map {
            CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: $0] as CFDictionary)
        }
        let fallbacks = CTFontDescriptorCreateWithAttributes(
            [kCTFontCascadeListAttribute: families] as CFDictionary
        )
        let backed = CTFontCreateCopyWithAttributes(font, 0, nil, fallbacks)
        return [.coreText(kCTFontAttributeName): backed]
    }

    @MainActor private static func printed(_ color: ThemeColor) -> CGColor {
        // Said outright, so that paper does not depend on what SwiftUI takes for granted.
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        return color.light.resolve(in: environment).cgColor
    }

    /// In points. A text style is a third larger on iPhone than on a Mac, and grows with
    /// the reader's text size; a sheet of paper does neither.
    private static func pointSize(of role: TextRole) -> CGFloat {
        switch role {
        case .title: 24
        case .heading: 14
        case .subheading: 12
        case .body: 11
        case .caption, .chip: 9
        }
    }

    private static func description(of role: TextRole, in fonts: Theme.Fonts) -> ThemeFont {
        switch role {
        case .title: fonts.titleDescription
        case .heading, .subheading: fonts.headingDescription
        case .body: fonts.bodyDescription
        case .caption, .chip: fonts.captionDescription
        }
    }
}

extension NSAttributedString.Key {
    static func coreText(_ name: CFString) -> Self { Self(name as String) }
}
