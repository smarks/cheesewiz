import CheeseWizCore
import SwiftUI

/// What the reader can set, look up and look after beside the cheeses: a screen on iPhone
/// and iPad, and the Settings window on the Mac.
struct SettingsScreen: View {
    /// What it opens on top of itself.
    private enum Topic: Hashable {
        case list(AttributeKind)
        case starterCheeses
        case photoCredits
        case privacyPolicy
    }

    let book: OpenBook
    @State private var opened: Topic?
    @Environment(\.theme) private var theme

    var body: some View {
        SettingsPage(title: Text(.settingsTitle)) {
            SettingsSection(title: .settingsAppearance) { ThemeChoices() }
            SettingsSection(title: .settingsCloud) { BookOnThisDevice(files: book.files) }
            SettingsSection(title: .settingsLists) {
                Text(.settingsListsAbout).quietText()
                ForEach(book.kinds.all) { kind in
                    SettingsRow(
                        title: Text(kind.label),
                        detail: .settingsListCount(book.snapshot.values(ofKind: kind).count)
                    ) {
                        opened = .list(kind)
                    }
                    .accessibilityIdentifier("list-\(kind.key)")
                }
            }
            VStack(spacing: theme.spacing.gap) {
                row(.settingsStarters, opening: .starterCheeses)
                    .accessibilityIdentifier("starter-cheeses")
                row(.settingsCredits, opening: .photoCredits)
                    .accessibilityIdentifier("photo-credits")
                row(.settingsPrivacy, opening: .privacyPolicy)
                    .accessibilityIdentifier("privacy-policy")
            }
            SettingsSection(title: .settingsAbout) { AboutTheApp() }
        }
        .navigationDestination(item: $opened) { topic in
            switch topic {
            case .list(let kind): ValueListScreen(book: book, kind: kind)
            case .starterCheeses: StarterCheesesScreen(book: book)
            case .photoCredits: PhotoCreditsScreen(book: book)
            case .privacyPolicy: PrivacyPolicyScreen(book: book)
            }
        }
    }

    /// A section that is a page of its own.
    @ViewBuilder
    private func row(_ title: LocalizedStringResource, opening topic: Topic) -> some View {
        PageRule()
        SettingsRow(title: Text(title).font(theme.fonts.heading)) { opened = topic }
    }
}

/// Where the book is kept, and how much room it takes. Phase 8 of docs/plan.md puts the
/// state of the sync here, in place of the first sentence.
private struct BookOnThisDevice: View {
    /// Nil for a book in memory only, which takes no room.
    let files: BookFiles?
    @State private var size: Result<Int, any Error>?

    var body: some View {
        Text(.settingsCloudLocal).accessibilityIdentifier("cloud-state")
        if let files {
            Text(sizeInWords)
                .quietText()
                .accessibilityIdentifier("book-size")
                .task {
                    do {
                        size = .success(try await files.byteCount())
                    } catch {
                        size = .failure(error)
                    }
                }
        }
    }

    private var sizeInWords: LocalizedStringResource {
        switch size {
        case .success(let bytes): .settingsCloudSize(Int64(bytes).formatted(.byteCount(style: .file)))
        case .failure(let error): .settingsCloudUnmeasured(error.reasonInWords)
        case nil: .settingsCloudMeasuring
        }
    }
}

private struct AboutTheApp: View {
    var body: some View {
        let app = Bundle.main.infoDictionary ?? [:]
        let name = app["CFBundleDisplayName"] as? String ?? ""  // not displayed
        let version = app["CFBundleShortVersionString"] as? String ?? ""  // not displayed
        let build = app["CFBundleVersion"] as? String ?? ""  // not displayed
        Text(.settingsAboutVersion(name, version, build)).accessibilityIdentifier("app-version")
        Text(.settingsAboutLine)
        WebLink(title: Text(.settingsAboutSource), address: WebAddress.source)
        WebLink(title: Text(.settingsAboutLicense), address: WebAddress.license)
    }
}

/// The pages on the web that Settings leads to, beside those that each photo names.
enum WebAddress {
    static let source = URL(string: "https://github.com/smarks/cheesewiz")!  // not displayed
    static let license = source.appending(path: "blob/main/LICENSE")  // not displayed
    static let openStreetMap = URL(string: "https://www.openstreetmap.org/copyright")!  // not displayed
}
