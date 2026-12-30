import CheeseWizCore
import SwiftUI

/// The exports under way, the files that wait to be shared, and what became of the rest. They
/// are the same in every gallery and on every page, so each says which photos it means.
struct PhotoExportRows: View {
    let exports: PhotoExports

    var body: some View {
        ForEach(exports.underWay) { export in
            PhotoProgressRow(
                message: .photosExporting(export.count, export.name),
                identifier: "photos-exporting"  // not displayed
            )
        }
        ForEach(exports.shares) { share in
            ReadyToShareRow(share: share) { exports.dismiss(share) }
        }
        ForEach(exports.notices) { notice in
            PhotoNoticeRow(
                message: notice.message,
                reason: notice.reason,
                isForSettings: notice.isForSettings,
                identifier: "photos-exported"  // not displayed
            ) { exports.dismiss(notice) }
        }
    }
}

/// Files that are ready. In the gallery they were asked for in the share sheet opens by
/// itself, over this row. Anywhere else they wait here, since the reader is at something else.
private struct ReadyToShareRow: View {
    let share: PhotoExports.Share
    let dismiss: () -> Void
    @State private var opened: PhotoExports.Share?
    @Environment(\.announcer) private var announcer

    var body: some View {
        let message = String(localized: .photosReadyToShare(share.files.count, share.name))
        RowOrStack(spacing: 12) {
            Text(message)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("photos-ready")
            Button(.photosShare) { opened = share }
                .accessibilityIdentifier("photos-ready-share")
                .opensShareSheet(for: $opened)
            Button(.troubleDismiss, action: dismiss)
                .accessibilityIdentifier("photos-ready-dismiss")
        }
        .buttonStyle(PillButtonStyle())
        .padding(12)
        .fieldOutline()
        .onAppear { announcer.say(message) }
    }
}
