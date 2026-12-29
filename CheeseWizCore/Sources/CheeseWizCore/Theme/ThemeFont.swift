import CoreText
import SwiftUI

#if canImport(UIKit)
    private typealias PlatformFont = UIFont
    private typealias PlatformFontDescriptor = UIFontDescriptor
#else
    private typealias PlatformFont = NSFont
    private typealias PlatformFontDescriptor = NSFontDescriptor
#endif

/// A font as a theme describes it. A SwiftUI `Font` does not say what it is made of, so
/// the one for the screen and the one for paper are both made from this.
///
/// A family is looked up where the font is used, on the main actor. With many tasks looking
/// one up while others set their first text, macOS 27.3 has left them all waiting for good:
/// every thread that Swift runs tasks on was inside Core Text. A lock did not prevent it,
/// nor did having `PaperStyle` ask for the list of families.
struct ThemeFont: Sendable {
    private let textStyle: Font.TextStyle
    private let family: String?
    private let design: Font.Design
    private let weight: Font.Weight

    /// The system font.
    init(
        _ textStyle: Font.TextStyle,
        design: Font.Design = .default,
        weight: Font.Weight = .regular
    ) {
        self.textStyle = textStyle
        family = nil
        self.design = design
        self.weight = weight
    }

    /// Any other font, by the name of its family as Font Book shows it: `Avenir Next`, not
    /// `AvenirNext-Bold`. On a device that does not have the family, the system font takes
    /// its place on the screen and on paper. `InstalledFontsTests` fails if that would
    /// happen to a theme the reader can choose.
    init(_ textStyle: Font.TextStyle, family: String, weight: Font.Weight = .regular) {
        self.textStyle = textStyle
        self.family = family
        design = .default
        self.weight = weight
    }

    /// The family the theme asks for, if this device does not have it.
    @MainActor var missingFamily: String? { nameInFamily == nil ? family : nil }

    /// Grows with the reader's text size, whichever typeface it is.
    @MainActor var onScreen: Font {
        guard let nameInFamily else {
            return .system(textStyle, design: design, weight: weight)
        }
        return .custom(nameInFamily, size: usualFont.pointSize, relativeTo: textStyle)
    }

    /// Stays at `size`: a sheet of paper has no text size setting.
    @MainActor func onPaper(size: CGFloat) -> CTFont {
        if let nameInFamily { return CTFontCreateWithName(nameInFamily as CFString, size, nil) }
        let system = PlatformFont.systemFont(ofSize: size, weight: .init(weight))
        let descriptor = system.fontDescriptor
        let designed = descriptor.withDesign(.init(design)) ?? descriptor
        return CTFontCreateWithFontDescriptor(designed as CTFontDescriptor, size, nil)
    }

    /// The name of the font in the family that is nearest to the weight, such as
    /// `AvenirNext-Bold`, or `nil` without the family. Screen and paper both use it: asked
    /// for a weight, SwiftUI and Core Text can choose different fonts of one family.
    ///
    /// The family is looked up among the installed ones before anything is asked of it: for
    /// one that the system offers to download, matching opens a dialog and waits for the
    /// answer. It is matched, because a font made from the same request would quietly be
    /// Helvetica.
    @MainActor private var nameInFamily: String? {
        guard let family, Self.installedFamilies.contains(family) else { return nil }
        let wanted: [CFString: Any] = [
            kCTFontFamilyNameAttribute: family,
            kCTFontTraitsAttribute: [kCTFontWeightTrait: PlatformFont.Weight(weight).rawValue],
        ]
        let mandatory: Set = [kCTFontFamilyNameAttribute as String]
        return CTFontDescriptorCreateMatchingFontDescriptor(
            CTFontDescriptorCreateWithAttributes(wanted as CFDictionary),
            mandatory as CFSet
        ).flatMap { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String }
    }

    @MainActor private static let installedFamilies = Set(
        CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
    )

    /// The system font in this text style, at the size it has before the reader changes it.
    private var usualFont: PlatformFont {
        #if canImport(UIKit)
            .preferredFont(
                forTextStyle: .init(textStyle),
                compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)
            )
        #else
            .preferredFont(forTextStyle: .init(textStyle))
        #endif
    }
}

// MARK: The system's names for SwiftUI's

extension PlatformFont.Weight {
    /// These nine are all there are: SwiftUI has no way to make another.
    fileprivate init(_ weight: Font.Weight) {
        let weights: [Font.Weight: Self] = [
            .ultraLight: .ultraLight, .thin: .thin, .light: .light, .regular: .regular,
            .medium: .medium, .semibold: .semibold, .bold: .bold, .heavy: .heavy,
            .black: .black,
        ]
        self = weights[weight] ?? .regular
    }
}

extension PlatformFontDescriptor.SystemDesign {
    fileprivate init(_ design: Font.Design) {
        self =
            switch design {
            case .serif: .serif
            case .rounded: .rounded
            case .monospaced: .monospaced
            case .default: .default
            @unknown default: .default
            }
    }
}

extension PlatformFont.TextStyle {
    fileprivate init(_ style: Font.TextStyle) {
        self =
            switch style {
            case .largeTitle: .largeTitle
            case .title: .title1
            case .title2: .title2
            case .title3: .title3
            case .headline: .headline
            case .subheadline: .subheadline
            case .body: .body
            case .callout: .callout
            case .footnote: .footnote
            case .caption: .caption1
            case .caption2: .caption2
            @unknown default: .body
            }
    }
}
