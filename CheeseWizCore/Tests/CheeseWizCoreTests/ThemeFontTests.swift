import CoreText
import SwiftUI
import Testing

@testable import CheeseWizCore

/// Georgia and Avenir Next come with every Mac and iPhone; Georgia has two weights, Avenir
/// Next has six.
@MainActor
struct ThemeFontTests {
    private static let weights: [Font.Weight] = [
        .ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black,
    ]

    @available(iOS 26, macOS 26, *)
    @Test func everyThemeIsPrintedInTheTypefacesItIsShownIn() {
        for theme in Theme.all { expectSameTypefaces(in: theme.fonts) }
    }

    @available(iOS 26, macOS 26, *)
    @Test func plainIsShownInTheSystemsOwnTextStyles() {
        let fonts = Theme.plain.fonts
        for (font, system) in [
            (fonts.title, Font.largeTitle.bold()), (fonts.heading, .headline),
            (fonts.body, .body), (fonts.caption, .caption),
        ] {
            expect(resolved(font), toLookLike: resolved(system))
            #expect(CTFontGetSize(resolved(font)) == CTFontGetSize(resolved(system)))
        }
    }

    @available(iOS 26, macOS 26, *)
    @Test func aNamedFamilyIsPrintedInTheTypefaceItIsShownIn() {
        for family in ["Georgia", "Avenir Next", "No Such Family"] {
            for weight in Self.weights {
                let font = ThemeFont(.body, family: family, weight: weight)
                expect(font.onPaper(size: 11), toLookLike: resolved(font.onScreen))
            }
        }
    }

    /// At one size, because the system draws some designs differently when they are small.
    @available(iOS 26, macOS 26, *)
    @Test func everySystemTypefaceIsFound() {
        for design in [Font.Design.default, .serif, .rounded, .monospaced] {
            for weight in Self.weights {
                let printed = ThemeFont(.body, design: design, weight: weight).onPaper(size: 11)
                let shown = Font.system(size: 11, weight: weight, design: design)
                expect(printed, toLookLike: resolved(shown))
            }
        }
    }

    @available(iOS 26, macOS 26, *)
    @Test func aNamedFamilyIsShownAtTheSizeOfItsTextStyle() {
        for style in Font.TextStyle.allCases {
            let shown = resolved(ThemeFont(style, family: "Georgia").onScreen)
            #expect(CTFontCopyFamilyName(shown) as String == "Georgia")
            #expect(CTFontGetSize(shown) == CTFontGetSize(resolved(.system(style))), "\(style)")
        }
    }

    @Test func aFamilyThatIsNotInstalledIsReportedAndGivesWayToTheSystemFont() {
        // The second is the name of a font, not of its family.
        for family in ["No Such Family", "Georgia-Bold", ""] {
            let font = ThemeFont(.title, family: family, weight: .bold)
            let system = ThemeFont(.title, weight: .bold)
            #expect(font.missingFamily == family)
            #expect(font.onScreen == system.onScreen)
            #expect(name(of: font.onPaper(size: 24)) == name(of: system.onPaper(size: 24)))
        }
        #expect(ThemeFont(.title, family: "Georgia").missingFamily == nil)
        // Core Text would take this for Georgia. That it is missing shows that the list of
        // installed families is asked first, and Core Text only for a family on it.
        #expect(ThemeFont(.title, family: "georgia").missingFamily == "georgia")
        #expect(ThemeFont(.title, design: .serif).missingFamily == nil)
    }

    @Test func aThemeTellsWhichOfItsFamiliesAreMissing() {
        let fonts = Theme.Fonts(
            title: ThemeFont(.title, family: "Missing Title"),
            heading: ThemeFont(.headline, family: "Missing Heading"),
            body: ThemeFont(.body, family: "Missing Body"),
            bodyStrong: ThemeFont(.body, family: "Missing Strong"),
            caption: ThemeFont(.caption, family: "Missing Caption")
        )
        let missing = [
            "Missing Title", "Missing Heading", "Missing Body", "Missing Strong",
            "Missing Caption",
        ]
        #expect(fonts.missingFamilies == missing)
    }

    // MARK: What SwiftUI makes of a font, which it tells from iOS 26 and macOS 26 on

    @available(iOS 26, macOS 26, *)
    private func resolved(_ font: Font) -> CTFont {
        font.resolve(in: EnvironmentValues().fontResolutionContext).ctFont
    }

    @available(iOS 26, macOS 26, *)
    private func expectSameTypefaces(in fonts: Theme.Fonts) {
        expect(fonts.titleDescription.onPaper(size: 24), toLookLike: resolved(fonts.title))
        expect(fonts.headingDescription.onPaper(size: 14), toLookLike: resolved(fonts.heading))
        expect(fonts.bodyDescription.onPaper(size: 11), toLookLike: resolved(fonts.body))
        expect(fonts.captionDescription.onPaper(size: 9), toLookLike: resolved(fonts.caption))
    }

    private func expect(_ printed: CTFont, toLookLike shown: CTFont) {
        #expect(name(of: printed) == name(of: shown))
        #expect(weight(of: printed) == weight(of: shown), "\(name(of: printed))")
    }

    private func name(of font: CTFont) -> String {
        CTFontCopyPostScriptName(font) as String
    }

    private func weight(of font: CTFont) -> Double? {
        let traits = CTFontCopyTraits(font) as? [CFString: Any]
        return (traits?[kCTFontWeightTrait] as? NSNumber)?.doubleValue
    }
}
