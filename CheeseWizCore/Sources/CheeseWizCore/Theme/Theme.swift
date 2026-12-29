import SwiftUI

/// Everything that decides how the app looks. Views read it from the environment and use
/// only its names; `SourceRulesTests` fails if a view names a color or a font itself.
///
/// To add a theme, write one file like `NotebookTheme.swift` and add it to `Theme.all`.
public struct Theme: Identifiable, Sendable {
    /// Stored as the reader's choice, so it must never change once released.
    public let id: String
    /// Looked up in the app's String Catalog.
    public let name: LocalizedStringResource
    public let colors: Colors
    public let fonts: Fonts
    public let shapes: Shapes

    public struct Colors: Sendable {
        public let paper: ThemeColor
        public let ink: ThemeColor
        public let rule: ThemeColor
        /// Used for links and buttons, so it has to be readable as text on `paper`.
        public let accent: ThemeColor
        public let chipFill: ThemeColor
        public let chipInk: ThemeColor
    }

    public struct Fonts: Sendable {
        public let title: Font
        public let heading: Font
        public let body: Font
        public let caption: Font
    }

    public struct Shapes: Sendable {
        public let cornerRadius: CGFloat
        /// The width of the border drawn around a photo.
        public let photoFrame: CGFloat
    }
}

extension Theme {
    /// Every theme the reader can choose, in the order they are offered.
    public static let all: [Theme] = [.notebook, .plain]
}

extension EnvironmentValues {
    @Entry public var theme: Theme = .notebook
}
