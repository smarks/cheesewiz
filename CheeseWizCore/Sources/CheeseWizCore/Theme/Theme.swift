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
    public let spacing = Spacing()

    public struct Colors: Sendable {
        public let paper: ThemeColor
        public let ink: ThemeColor
        /// For the lines that divide a page.
        public let rule: ThemeColor
        /// Around a field or a button, which it has to set off from `paper`.
        public let outline: ThemeColor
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
        let bodyStrongDescription: ThemeFont
        let captionDescription: ThemeFont

        @MainActor public var title: Font { titleDescription.onScreen }
        @MainActor public var heading: Font { headingDescription.onScreen }
        @MainActor public var body: Font { bodyDescription.onScreen }
        /// `body`, for the one entry of a list that stands out.
        @MainActor public var bodyStrong: Font { bodyStrongDescription.onScreen }
        @MainActor public var caption: Font { captionDescription.onScreen }

        /// The font families this device does not have, and shows in the system font.
        @MainActor public var missingFamilies: [String] {
            [
                titleDescription, headingDescription, bodyDescription, bodyStrongDescription,
                captionDescription,
            ].compactMap { $0.missingFamily }
        }

        init(
            title: ThemeFont,
            heading: ThemeFont,
            body: ThemeFont,
            bodyStrong: ThemeFont,
            caption: ThemeFont
        ) {
            titleDescription = title
            headingDescription = heading
            bodyDescription = body
            bodyStrongDescription = bodyStrong
            captionDescription = caption
        }
    }

    public struct Shapes: Sendable {
        public let cornerRadius: CGFloat
        public let chipCornerRadius: CGFloat
        /// The dash and the gap of the line around what is missing or disabled.
        public let dash: [CGFloat] = [4, 3]
        /// The width of the border drawn around a photo.
        public let photoFrame: CGFloat
    }

    /// The same in every theme.
    public struct Spacing: Sendable {
        /// The widest a page's column gets.
        public let pageWidth: CGFloat = 640
        /// The widest a page gets that sets its parts side by side.
        public let widePageWidth: CGFloat = 1200
        /// Between a page's column and the edges of the window.
        public let pageMargin = CGSize(width: 18, height: 12)
        /// Between one section of a page and the next.
        public let sectionGap: CGFloat = 14
        /// Between things that belong together, and around text on a background of its own.
        public let gap: CGFloat = 8
    }
}

extension Theme {
    /// Every theme the reader can choose, in the order they are offered.
    public static let all: [Theme] = [.notebook, .plain]
}

extension EnvironmentValues {
    @Entry public var theme: Theme = .notebook
}
