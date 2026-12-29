import CoreGraphics
import CoreText
import SwiftUI
import Testing

@testable import CheeseWizCore

@MainActor
struct PaperStyleTests {
    @Test func theColorsAreTheLightOnes() throws {
        for theme in Theme.all {
            let style = PaperStyle(theme, paperColor: .theme)
            #expect(try lightness(of: style.paper) > 0.9, "\(theme.id)")
            #expect(try lightness(of: style.ink) < 0.2, "\(theme.id)")
        }
    }

    #if canImport(AppKit)
        @Test func theColorsAreTheLightOnesInDarkModeToo() throws {
            let dark = try #require(NSAppearance(named: .darkAqua))
            for theme in Theme.all {
                let light = PaperStyle(theme, paperColor: .theme)
                dark.performAsCurrentDrawingAppearance {
                    let style = PaperStyle(theme, paperColor: .theme)
                    #expect(style.paper == light.paper, "\(theme.id)")
                    #expect(style.ink == light.ink, "\(theme.id)")
                    #expect(style.chipFill == light.chipFill, "\(theme.id)")
                }
            }
        }
    #endif

    private func lightness(of color: CGColor) throws -> CGFloat {
        let components = try #require(color.components)
        try #require(components.count == 4)
        return components.prefix(3).reduce(0, +) / 3
    }
}
