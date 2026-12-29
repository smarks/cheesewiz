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

    /// Views use the fonts; `PaperStyle` uses the descriptions they are made from.
    public struct Fonts: Sendable {
        let titleDescription: ThemeFont
        let headingDescription: ThemeFont
        let bodyDescription: ThemeFont
        let captionDescription: ThemeFont

        @MainActor public var title: Font { titleDescription.onScreen }
        @MainActor public var heading: Font { headingDescription.onScreen }
        @MainActor public var body: Font { bodyDescription.onScreen }
        @MainActor public var caption: Font { captionDescription.onScreen }

        /// The font families this device does not have, and shows in the system font.
        @MainActor public var missingFamilies: [String] {
            [titleDescription, headingDescription, bodyDescription, captionDescription]
                .compactMap { $0.missingFamily }
        }

        init(title: ThemeFont, heading: ThemeFont, body: ThemeFont, caption: ThemeFont) {
            titleDescription = title
            headingDescription = heading
            bodyDescription = body
            captionDescription = caption
        }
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
