import CheeseWizCore
import SwiftUI

/// The privacy policy, from the file in the repository that the App Store listing links to.
struct PrivacyPolicyScreen: View {
    let book: OpenBook
    /// Read once, when the page opens.
    @State private var policy: Result<PrivacyPolicy, any Error>?
    @Environment(\.theme) private var theme

    var body: some View {
        SettingsPage(title: Text(.settingsPrivacy)) {
            switch policy {
            case .success(let policy):
                ForEach(policy.paragraphs.indices, id: \.self) { index in
                    let paragraph = policy.paragraphs[index]
                    if paragraph.isHeading {
                        Text(paragraph.text)
                            .font(theme.fonts.heading)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        Text(paragraph.text).accessibilityIdentifier("policy-paragraph")
                    }
                }
            case .failure(let error): UnreadPart(error: error)
            case nil: EmptyView()
            }
        }
        .onSettingsPaper(of: book)
        .onAppear { policy = Result { try PrivacyPolicy.bundled() } }
    }
}

/// The text of PRIVACY.md, which is headings and paragraphs with a blank line between.
struct PrivacyPolicy {
    struct Paragraph {
        let text: AttributedString
        let isHeading: Bool
    }

    /// All but the title, which the page has from the String Catalog.
    let paragraphs: [Paragraph]

    static func bundled() throws -> PrivacyPolicy {
        let name = "PRIVACY.md"  // not displayed
        guard let file = Bundle.main.url(forResource: name, withExtension: nil) else {
            throw BundledFileError.notFound(name)
        }
        return try PrivacyPolicy(String(contentsOf: file, encoding: .utf8))
    }

    init(_ markdown: String) throws {
        paragraphs = try markdown.split(separator: "\n\n").dropFirst().map { block in  // not displayed
            let words = block.drop { $0 == "#" }  // not displayed
            return try Paragraph(
                text: AttributedString(markdown: String(words)),
                isHeading: block.first == "#"  // not displayed
            )
        }
    }
}
