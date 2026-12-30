import SwiftUI

extension View {
    /// Opens the system's share sheet while there is something to share, and says so when it
    /// has closed by setting that to nil. On the Mac it opens at this view.
    func opensShareSheet(for share: Binding<PhotoExports.Share?>) -> some View {
        #if os(macOS)
            background { SharingAnchor(share: share) }
        #else
            sheet(item: share) { share in
                ShareSheet(items: share.items).presentationDetents([.medium, .large])
            }
        #endif
    }
}

#if os(macOS)
    private struct SharingAnchor: NSViewRepresentable {
        @Binding var share: PhotoExports.Share?

        func makeCoordinator() -> SharingPicker { SharingPicker() }

        func makeNSView(context: Context) -> NSView { NSView() }

        func updateNSView(_ view: NSView, context: Context) {
            guard let share, view.window != nil else { return }
            context.coordinator.open(share, at: view) { self.share = nil }
        }
    }

    /// The Mac's list of what can be done with files, for as long as it is open.
    @MainActor
    final class SharingPicker: NSObject, @preconcurrency NSSharingServicePickerDelegate {
        private var picker: NSSharingServicePicker?
        private var whenClosed: () -> Void = {}

        /// Does nothing while the list is open.
        fileprivate func open(
            _ share: PhotoExports.Share, at view: NSView, whenClosed: @escaping () -> Void
        ) {
            guard picker == nil else { return }
            self.whenClosed = whenClosed
            let picker = NSSharingServicePicker(items: share.items)
            picker.delegate = self
            self.picker = picker
            // After this update of the view, during which nothing may be opened.
            Task { picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY) }
        }

        func sharingServicePicker(
            _ picker: NSSharingServicePicker, didChoose service: NSSharingService?
        ) {
            self.picker = nil
            whenClosed()
        }

        func sharingServicePicker(
            _ picker: NSSharingServicePicker, sharingServicesForItems items: [Any],
            proposedSharingServices proposed: [NSSharingService]
        ) -> [NSSharingService] {
            proposed + Self.servicesForFilesAlone(among: items)
        }

        /// The Photos app is not offered for files with a text beside them. It gets the files
        /// alone, which carry the credits too, and so does AirDrop where it asks for that.
        static func servicesForFilesAlone(among items: [Any]) -> [NSSharingService] {
            let files = items.filter { $0 is URL }
            return [.addToIPhoto, .sendViaAirDrop].compactMap(NSSharingService.init(named:))
                .filter { !$0.canPerform(withItems: items) && $0.canPerform(withItems: files) }
                .map { service in
                    NSSharingService(
                        title: service.title, image: service.image, alternateImage: nil
                    ) { service.perform(withItems: files) }
                }
        }
    }
#else
    private struct ShareSheet: UIViewControllerRepresentable {
        let items: [Any]

        func makeUIViewController(context: Context) -> UIActivityViewController {
            UIActivityViewController(activityItems: items, applicationActivities: nil)
        }

        func updateUIViewController(_ sheet: UIActivityViewController, context: Context) {}
    }
#endif
