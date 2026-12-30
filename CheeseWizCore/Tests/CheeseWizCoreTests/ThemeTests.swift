import SwiftUI
import Testing

@testable import CheeseWizCore

struct ThemeTests {
    struct Appearance: CustomTestStringConvertible {
        let scheme: ColorScheme
        let contrast: ColorSchemeContrast
        var testDescription: String { "\(scheme), \(contrast) contrast" }

        static let all = [
            Appearance(scheme: .light, contrast: .standard),
            Appearance(scheme: .dark, contrast: .standard),
            Appearance(scheme: .light, contrast: .increased),
            Appearance(scheme: .dark, contrast: .increased),
        ]
    }

    @Test func identifiersAreUniqueAndTheDefaultIsRegistered() {
        let identifiers = Theme.all.map(\.id)
        #expect(Set(identifiers).count == identifiers.count)
        #expect(identifiers.contains(EnvironmentValues().theme.id))
    }

    @Test func colorsFollowDarkMode() {
        var environment = EnvironmentValues()
        let paper = Theme.notebook.colors.paper
        environment.colorScheme = .light
        #expect(paper.resolve(in: environment) == paper.light)
        environment.colorScheme = .dark
        #expect(paper.resolve(in: environment) == paper.dark)
    }

    @Test func everyAppearanceHasItsOwnPaper() {
        let paper = Theme.notebook.colors.paper
        let shades = Appearance.all.map {
            paper.color(for: $0.scheme, contrast: $0.contrast)
        }
        #expect(
            shades
                == [
                    paper.light, paper.dark, paper.lightHighContrast,
                    paper.darkHighContrast,
                ]
        )
        #expect(Set(shades).count == 4)
    }

    /// WCAG 2.1 asks 4.5 to 1 of ordinary text and 7 to 1 of enhanced contrast.
    @Test(arguments: Appearance.all)
    func notebookTextIsReadable(in appearance: Appearance) {
        let colors = Theme.notebook.colors
        let required = appearance.contrast == .increased ? 7.0 : 4.5
        let pairs = [
            ("ink on paper", colors.ink, colors.paper),
            ("accent on paper", colors.accent, colors.paper),
            ("chip ink on chip fill", colors.chipInk, colors.chipFill),
        ]
        for (name, text, background) in pairs {
            let ratio = contrastRatio(text, background, in: appearance)
            #expect(ratio >= required, "\(name) is \(ratio) to 1")
        }
    }

    /// WCAG 2.1 asks 3 to 1 of what shows where a control is.
    @Test(arguments: Appearance.all)
    func notebookFieldsAndButtonsStandOut(in appearance: Appearance) {
        let colors = Theme.notebook.colors
        let ratio = contrastRatio(colors.outline, colors.paper, in: appearance)
        #expect(ratio >= 3, "outline on paper is \(ratio) to 1")
    }

    private func contrastRatio(
        _ first: ThemeColor,
        _ second: ThemeColor,
        in appearance: Appearance
    ) -> Double {
        contrastRatio(
            first.color(for: appearance.scheme, contrast: appearance.contrast),
            second.color(for: appearance.scheme, contrast: appearance.contrast)
        )
    }

    private func contrastRatio(_ first: Color, _ second: Color) -> Double {
        let luminances = [first, second].map(relativeLuminance).sorted()
        return (luminances[1] + 0.05) / (luminances[0] + 0.05)
    }

    private func relativeLuminance(_ color: Color) -> Double {
        let resolved = color.resolve(in: EnvironmentValues())
        return 0.2126 * Double(resolved.linearRed)
            + 0.7152 * Double(resolved.linearGreen)
            + 0.0722 * Double(resolved.linearBlue)
    }
}
