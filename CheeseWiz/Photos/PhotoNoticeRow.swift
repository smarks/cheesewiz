import CheeseWizCore
import SwiftUI

/// What became of photos that were added or exported. It stays until it is dismissed.
struct PhotoNoticeRow: View {
    let message: String
    var reason: String?
    /// Whether the system's settings are where the reader can put it right.
    var isForSettings = false
    /// Whether it is to be said aloud now. A row can come back with its page.
    var isNews: () -> Bool = { true }
    var tryAgain: (() -> Void)?
    /// Whether a photo goes with the row that exists nowhere else.
    var losesPhotos = false
    let identifier: String
    let dismiss: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.announcer) private var announcer
    #if os(iOS)
        @Environment(\.openURL) private var openURL
    #endif

    var body: some View {
        RowOrStack(spacing: 12) {
            if reason != nil {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(theme.colors.accent)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(message)
                if let reason { Text(reason).quietText() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
            // One under the other, since three side by side leave the words no room.
            VStack(alignment: .leading, spacing: 4) {
                #if os(iOS)
                    if isForSettings, let settings = URL(string: UIApplication.openSettingsURLString) {
                        Button(.photosOpenSettings) { openURL(settings) }
                            .accessibilityIdentifier("\(identifier)-settings")
                    }
                #endif
                if let tryAgain {
                    Button(.troubleRetry, action: tryAgain)
                        .accessibilityIdentifier("\(identifier)-retry")
                }
                Button(losesPhotos ? .photosDiscard : .troubleDismiss, action: dismiss)
                    .accessibilityIdentifier("\(identifier)-dismiss")
            }
        }
        .buttonStyle(PillButtonStyle())
        .padding(12)
        .fieldOutline()
        .onChange(of: message, initial: true) {
            guard isNews() else { return }
            announcer.say([message, reason].compactMap(\.self).joined(separator: " "))  // not displayed
        }
    }
}
