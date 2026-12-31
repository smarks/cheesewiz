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

/// Waits for what a window comes to in its own time, and goes on as soon as it is true. The
/// limit is for a test that fails. On a loaded machine one look can take longer than the
/// limit, so only a look that began after it is the last.
@MainActor
func wait(
    until description: @autoclosure () -> String = "what the test waits for",
    sourceLocation: SourceLocation = #_sourceLocation,
    betweenLooks: () -> Void = {},
    _ isTrue: () throws -> Bool
) async throws {
    let limit = ContinuousClock.now + .seconds(60)
    while true {
        let isLastLook = ContinuousClock.now >= limit
        if try isTrue() { return }
        try #require(
            !isLastLook, "never came true: \(description())", sourceLocation: sourceLocation)
        try await Task.sleep(for: .milliseconds(10))
        betweenLooks()
    }
}
