#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// Draws the screens of the logs without showing a window, and keeps the images in the
    /// test results, as `MacPageImageTests` does for the page.
    @MainActor
    struct MacLogImageTests {
        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theScreensAreDrawn(in appearance: NSAppearance.Name) throws {
            let log = try LogFixture()
            for (name, screen) in [
                ("tastings", Screen.tastings(log.cheese)), ("makes", .makes(log.cheese)),
                ("batch", .batch(log.batch)),
            ] {
                log.book.screens = [screen]
                try draw(log.book, in: appearance, named: "Mac \(name) \(appearance.rawValue)")
            }
        }

        private func draw(
            _ book: OpenBook,
            in appearance: NSAppearance.Name,
            named name: String
        ) throws {
            let size = NSSize(width: 640, height: 860)
            let view = NSHostingView(rootView: BookRoot(opener: BookOpener { book }))
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            window.close()
            let image = try #require(bitmap.representation(using: .png, properties: [:]))
            Attachment.record(image, named: "\(name).png")
        }
    }
#endif
