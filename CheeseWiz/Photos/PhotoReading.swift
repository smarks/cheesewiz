import CheeseWizCore
import Foundation

#if os(iOS)
    import UIKit
#endif

/// What makes a photo for the book out of a file's bytes. The app has `PhotoImporter`; a test
/// can put one in its place that waits to be told to go on.
protocol PhotoReading: Sendable {
    func read(_ data: Data, timeZone: TimeZone) async throws -> ImportedPhoto
}

extension PhotoImporter: PhotoReading {}

/// Asks iOS to let the app go on for a while when the reader leaves it with photos still on
/// their way. The Mac does not stop an app that is out of sight.
@MainActor
final class BackgroundTime {
    #if os(iOS)
        private var identifier = UIBackgroundTaskIdentifier.invalid

        func keepAwake(_ isNeeded: Bool) {
            guard isNeeded else { return giveBack() }
            guard identifier == .invalid else { return }
            identifier = UIApplication.shared.beginBackgroundTask { [weak self] in
                // iOS ends an app that keeps the time beyond this.
                MainActor.assumeIsolated { self?.giveBack() }
            }
        }

        private func giveBack() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
    #else
        func keepAwake(_ isNeeded: Bool) {}
    #endif
}
