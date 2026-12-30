import SwiftUI
import Testing

#if os(macOS)
    typealias PlatformView = NSView
    typealias HostingController = NSHostingController
#else
    typealias PlatformView = UIView
    typealias HostingController = UIHostingController
#endif

extension PlatformView {
    /// The views of one kind among this one and all inside it.
    func all<Kind: PlatformView>(_ kind: Kind.Type) -> [Kind] {
        ((self as? Kind).map { [$0] } ?? []) + subviews.flatMap { $0.all(kind) }
    }
}

/// Waits for what a window comes to in its own time.
@MainActor
func wait(
    sourceLocation: SourceLocation = #_sourceLocation,
    until isTrue: () throws -> Bool
) async throws {
    let limit = ContinuousClock.now + .seconds(30)
    while try !isTrue() {
        try #require(
            ContinuousClock.now < limit,
            "what the test waits for did not come",
            sourceLocation: sourceLocation
        )
        try await Task.sleep(for: .milliseconds(20))
    }
}
