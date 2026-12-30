import CheeseWizCore
import SwiftUI

/// One thing that went wrong, on the page until it is dealt with.
struct TroubleRow: View {
    let trouble: Trouble
    let dealWith: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.announcer) private var announcer

    var body: some View {
        RowOrStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(theme.colors.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(trouble.message)
                Text(trouble.reason).quietText()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("trouble")
            Button(remedy, action: dealWith)
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("trouble-remedy")
        }
        .padding(12)
        .fieldOutline()
        .padding([.horizontal, .top], 16)
        .onChange(of: trouble.occurrence, initial: true) {
            announcer.say("\(String(localized: trouble.message)) \(trouble.reason)")  // not displayed
        }
    }

    private var remedy: LocalizedStringResource {
        switch trouble.kind {
        case .saving, .reading, .seeding: .troubleRetry
        case .changing: .troubleDismiss
        }
    }
}

/// Has VoiceOver say something. A test puts one of its own in the environment, and listens.
struct Announcer: Sendable {
    var say: @MainActor @Sendable (String) -> Void = {
        AccessibilityNotification.Announcement($0).post()
    }
}

extension EnvironmentValues {
    @Entry var announcer = Announcer()
}
