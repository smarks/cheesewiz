import CheeseWizCore
import SwiftUI

#if os(iOS)
    /// Opens Settings from a page's bar. The Mac has its Settings window in the app's own menu.
    struct SettingsButton: View {
        let book: OpenBook
        @Environment(\.theme) private var theme

        var body: some View {
            Button(.settingsTitle, systemImage: "gearshape") { book.open(.settings) }
                .tint(theme.colors.ink)
                .accessibilityIdentifier("settings-button")
        }
    }
#endif

/// A page of Settings: one column that scrolls, headed by its title.
struct SettingsPage<Content: View>: View {
    let title: Text
    /// False where a field on the page holds the same words.
    var showsTitle = true
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                if showsTitle {
                    title
                        .font(theme.fonts.title)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("page-title")
                }
                content
            }
            .pageColumn()
        }
        .navigationTitle(title)
        // The page has it, in type that grows and with room to wrap.
        .toolbar(removing: .title)
    }
}

extension View {
    /// The paper, the rows of trouble, and Home and Back, for a page that Settings opens on top
    /// of itself, or over a page it has opened. `isFreeToGo` is asked before Home is opened.
    func onSettingsPaper(
        of book: OpenBook, over title: LocalizedStringResource = .settingsTitle,
        isFreeToGo: @escaping () -> Bool = { true }
    ) -> some View {
        modifier(SettingsPaper(book: book, below: title, isFreeToGo: isFreeToGo))
    }
}

private struct SettingsPaper: ViewModifier {
    let book: OpenBook
    /// What heads the page under this one.
    let below: LocalizedStringResource
    let isFreeToGo: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            // The page below has the same rows, and says them aloud.
            TroubleList(book: book).environment(\.announcer, Announcer { _ in })
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
        // These pages are not among the book's screens.
        .waysOut(home: home, back: WayBack(name: String(localized: below)) { dismiss() })
    }

    private var home: (() -> Void)? {
        SettingsPlacement.isOverTheBook ? { if isFreeToGo() { book.openHome() } } : nil
    }
}

enum SettingsPlacement {
    /// Whether Home leads out of Settings. On the Mac it has a window of its own, beside the
    /// one of the book.
    #if os(iOS)
        static let isOverTheBook = true
    #else
        static let isOverTheBook = false
    #endif
}

struct SettingsSection<Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            PageRule()
            Text(title).font(theme.fonts.heading).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A line that opens a page, with what is told of it at the other edge.
struct SettingsRow: View {
    let title: Text
    var detail: LocalizedStringResource?
    let open: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: theme.spacing.gap) {
                RowOrStack(spacing: theme.spacing.gap) {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    if let detail { Text(detail).quietText() }
                }
                Image(systemName: "chevron.forward").quietText().accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 6)
            .touchTarget()
        }
        .buttonStyle(.plain)
    }
}

struct SettingsField: View {
    @Binding var text: String
    let prompt: LocalizedStringResource
    var onReturn: () -> Void = {}
    @Environment(\.theme) private var theme

    var body: some View {
        TextField(text: $text, prompt: Text(verbatim: "")) {}
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .onSubmit(onReturn)
            .quietPrompt(prompt, isEmpty: text.isEmpty)
            .padding(theme.spacing.gap)
            .fieldOutline()
    }
}

/// A link to a page on the web, which opens in the browser.
struct WebLink: View {
    let title: Text
    let address: URL
    @Environment(\.theme) private var theme

    var body: some View {
        Link(destination: address) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                title.multilineTextAlignment(.leading)
                Image(systemName: "arrow.up.forward").font(theme.fonts.caption)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(theme.colors.accent)
            .touchTarget()
        }
    }
}

/// What a page says where something that comes with the app could not be read.
struct UnreadPart: View {
    let error: any Error

    var body: some View {
        Text(.settingsUnread(error.reasonInWords)).accessibilityIdentifier("settings-unread")
    }
}
