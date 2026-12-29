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
            accent: ThemeColor(system: .accentColor),
            chipFill: ThemeColor(system: .platformFill),
            chipInk: ThemeColor(system: .primary)
        ),
        fonts: Fonts(
            title: .largeTitle.bold(),
            heading: .headline,
            body: .body,
            caption: .caption
        ),
        shapes: Shapes(cornerRadius: 10, photoFrame: 0)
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
