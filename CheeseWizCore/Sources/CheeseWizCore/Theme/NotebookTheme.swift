import SwiftUI

extension Theme {
    /// A cheesemonger's notebook: cream paper, rind yellows, serif headings.
    public static let notebook = Theme(
        id: "notebook",
        name: LocalizedStringResource("theme.notebook"),
        colors: Colors(
            paper: ThemeColor(
                light: 0xFBF6E9,
                dark: 0x211D17,
                lightHighContrast: 0xFFFDF6,
                darkHighContrast: 0x0F0D0A
            ),
            ink: ThemeColor(
                light: 0x2E2A24,
                dark: 0xF1E9D8,
                lightHighContrast: 0x14110C,
                darkHighContrast: 0xFFFBF0
            ),
            rule: ThemeColor(
                light: 0xCFC4A8,
                dark: 0x4A4234,
                lightHighContrast: 0x7A6E52,
                darkHighContrast: 0xA8997A
            ),
            outline: ThemeColor(
                light: 0x92876B,
                dark: 0x7D715A,
                lightHighContrast: 0x7A6E52,
                darkHighContrast: 0xA8997A
            ),
            accent: ThemeColor(
                light: 0x8A5A0C,
                dark: 0xE0A33A,
                lightHighContrast: 0x5F3C00,
                darkHighContrast: 0xFFC45C
            ),
            chipFill: ThemeColor(
                light: 0xF3E2B8,
                dark: 0x4A3814,
                lightHighContrast: 0xF3E2B8,
                darkHighContrast: 0x3A2A0A
            ),
            chipInk: ThemeColor(
                light: 0x6B4A0E,
                dark: 0xF5DDA6,
                lightHighContrast: 0x3D2900,
                darkHighContrast: 0xFFE9BE
            )
        ),
        fonts: Fonts(
            title: ThemeFont(.largeTitle, design: .serif, weight: .semibold),
            heading: ThemeFont(.title3, design: .serif, weight: .semibold),
            body: ThemeFont(.body),
            bodyStrong: ThemeFont(.body, weight: .bold),
            caption: ThemeFont(.caption)
        ),
        shapes: Shapes(cornerRadius: 8, chipCornerRadius: 12, photoFrame: 4)
    )
}
