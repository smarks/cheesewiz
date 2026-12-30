#if os(macOS)
    import AppKit
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// Draws the Mac's window content without showing a window. The images are kept in the
    /// test results, for looking at the page where UI tests cannot run.
    @MainActor
    struct MacPageImageTests {
        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func thePageIsDrawn(in appearance: NSAppearance.Name) throws {
            let book = try FixtureBook.cheeses.open()
            book.turnPage(.next)
            try draw(book, in: appearance, named: "Mac page \(appearance.rawValue)")
        }

        @Test func aFailedSaveIsDrawnOverThePage() throws {
            let test = try TestOpenBook(cheeses: "Comté", "Edam")
            test.disk.isFull = true
            test.book.addCheese()
            test.book.turnPage(.next)
            try draw(test.book, in: .aqua, named: "Mac failed save")
        }

        /// Fails if the image is blank: one color, or nothing but paper.
        private func draw(
            _ book: OpenBook,
            in appearance: NSAppearance.Name,
            named name: String
        ) throws {
            let size = NSSize(width: 640, height: 860)
            let root = BookRoot(opener: BookOpener { book })
            let view = NSHostingView(rootView: root)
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
            var pixelCounts: [NSColor: Int] = [:]
            for column in stride(from: 0, to: bitmap.pixelsWide, by: 3) {
                for row in stride(from: 0, to: bitmap.pixelsHigh, by: 3) {
                    if let color = bitmap.colorAt(x: column, y: row) {
                        pixelCounts[color, default: 0] += 1
                    }
                }
            }
            let sampled = pixelCounts.values.reduce(0, +)
            let mostCommon = try #require(pixelCounts.values.max())
            #expect(Double(mostCommon) / Double(sampled) < 0.95)
        }
    }
#endif
