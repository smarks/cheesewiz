import SwiftUI

extension Theme {
    /// System fonts and colors, for a reader who prefers them.
    public static let plain = Theme(
        id: "plain",
        name: LocalizedStringResource("theme.plain"),
        colors: Colors(
            paper: ThemeColor(system: .platformBackground),
            ink: ThemeColor(system: .primary),
            rule: ThemeColor(system: .platformSeparator),
            outline: ThemeColor(system: .secondary),
            accent: ThemeColor(system: .accentColor),
            chipFill: ThemeColor(system: .platformFill),
            chipInk: ThemeColor(system: .primary)
        ),
        fonts: Fonts(
            title: ThemeFont(.largeTitle, weight: .bold),
            heading: ThemeFont(.headline, weight: .platformHeadline),
            body: ThemeFont(.body),
            bodyStrong: ThemeFont(.body, weight: .bold),
            caption: ThemeFont(.caption)
        ),
        shapes: Shapes(cornerRadius: 10, chipCornerRadius: 12, photoFrame: 0)
    )
}

extension Color {
    #if canImport(UIKit)
        fileprivate static let platformBackground = Color(uiColor: .systemBackground)
        fileprivate static let platformSeparator = Color(uiColor: .separator)
        fileprivate static let platformFill = Color(uiColor: .secondarySystemFill)
    #else
        fileprivate static let platformBackground = Color(nsColor: .textBackgroundColor)
        fileprivate static let platformSeparator = Color(nsColor: .separatorColor)
        fileprivate static let platformFill = Color(nsColor: .secondarySystemFill)
    #endif
}

extension Font.Weight {
    /// What the system gives a headline by itself.
    #if canImport(UIKit)
        fileprivate static let platformHeadline = Font.Weight.semibold
    #else
        fileprivate static let platformHeadline = Font.Weight.bold
    #endif
}
