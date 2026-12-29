import CoreText
import SwiftUI
import Testing

@testable import CheeseWizCore

/// Here and not in `CheeseWizCore`, whose own tests run on a Mac only. A font that comes with
/// a theme is installed by the app, and has to be there on a Mac and on an iPhone; and only
/// an iPhone or iPad has a text size that the reader sets.
@MainActor
struct InstalledFontsTests {
    @Test func everyThemeFindsItsFonts() {
        for theme in Theme.all {
            #expect(theme.fonts.missingFamilies.isEmpty, "\(theme.id)")
        }
    }

    #if os(iOS)
        /// Georgia comes with every iPhone. SwiftUI tells what it makes of a font from iOS 26.
        @available(iOS 26, *)
        @Test func aNamedFontGrowsWithTheReadersTextSizeOnTheScreenOnly() {
            let font = ThemeFont(.body, family: "Georgia")
            let ordinary = shownSize(of: font, at: .large)
            #expect(shownSize(of: font, at: .accessibility5) > 2 * ordinary)
            #expect(CTFontGetSize(font.onPaper(size: 11)) == 11)
        }

        @available(iOS 26, *)
        private func shownSize(of font: ThemeFont, at size: DynamicTypeSize) -> CGFloat {
            var environment = EnvironmentValues()
            environment.dynamicTypeSize = size
            let shown = font.onScreen.resolve(in: environment.fontResolutionContext)
            return CTFontGetSize(shown.ctFont)
        }
    #endif
}
