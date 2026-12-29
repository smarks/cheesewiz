import SwiftUI

/// A color that knows its own Dark Mode and Increase Contrast versions.
public struct ThemeColor: ShapeStyle {
    let light: Color
    let dark: Color
    let lightHighContrast: Color
    let darkHighContrast: Color

    /// Each argument is a hexadecimal sRGB color, such as `0xFBF6E9`.
    init(light: UInt32, dark: UInt32, lightHighContrast: UInt32, darkHighContrast: UInt32) {
        self.light = Color(hexadecimal: light)
        self.dark = Color(hexadecimal: dark)
        self.lightHighContrast = Color(hexadecimal: lightHighContrast)
        self.darkHighContrast = Color(hexadecimal: darkHighContrast)
    }

    /// A system color, which adapts by itself.
    init(system color: Color) {
        light = color
        dark = color
        lightHighContrast = color
        darkHighContrast = color
    }

    public func resolve(in environment: EnvironmentValues) -> Color {
        color(for: environment.colorScheme, contrast: environment.colorSchemeContrast)
    }

    func color(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): darkHighContrast
        case (.dark, _): dark
        case (_, .increased): lightHighContrast
        default: light
        }
    }
}

extension Color {
    fileprivate init(hexadecimal: UInt32) {
        self.init(
            .sRGB,
            red: Double(hexadecimal >> 16 & 0xFF) / 255,
            green: Double(hexadecimal >> 8 & 0xFF) / 255,
            blue: Double(hexadecimal & 0xFF) / 255
        )
    }
}
