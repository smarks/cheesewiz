#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// A window as the app's own scene makes it, with the bar that the screen asks for, worked
    /// with real events and read as VoiceOver reads it.
    ///
    /// The app that runs the tests has a window too, and so may a test that is waiting. This
    /// one stands to the right of them all, so that its elements can be told from theirs.
    /// Nothing here gives way to another test, so none can open a window beside it.
    @MainActor
    final class BookWindow {
        enum Key: UInt16 {
            case `return` = 36
            case escape = 53
            case downArrow = 125
            case upArrow = 126

            fileprivate var characters: String {
                switch self {
                case .return: "\r"
                case .escape: "\u{1B}"
                case .downArrow: "\u{F701}"
                case .upArrow: "\u{F700}"
                }
            }
        }

        let book: OpenBook
        let window: NSWindow
        private(set) var said: [String] = []

        init(showing book: OpenBook, width: CGFloat = 640, height: CGFloat = 860) {
            self.book = book
            let others = NSApp.windows.filter(\.isVisible).map(\.frame.maxX)
            window = NSWindow(
                contentRect: NSRect(x: others.max() ?? 0, y: 0, width: width, height: height),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            let announcer = Announcer { [weak self] in self?.said.append($0) }
            window.contentView = NSHostingView(
                rootView: BookRoot(opener: BookOpener { book }).environment(\.announcer, announcer)
            )
            window.makeKeyAndOrderFront(nil)
        }

        func close() { window.close() }

        // MARK: Keys and clicks

        func press(_ key: Key) throws {
            try press(key.characters, keyCode: key.rawValue)
        }

        func press(_ characters: String, keyCode: UInt16) throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(
                    with: type,
                    location: .zero,
                    modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber,
                    context: nil,
                    characters: characters,
                    charactersIgnoringModifiers: characters,
                    isARepeat: false,
                    keyCode: keyCode
                )
                try window.sendEvent(#require(event))
            }
            RunLoop.main.run(until: .now)
        }

        /// Types after what is in the field.
        func type(_ text: String, into field: NSTextField) throws {
            if field.currentEditor() == nil { window.makeFirstResponder(field) }
            for letter in text { try press(String(letter), keyCode: 7) }
        }

        func fields(in view: NSView?) -> [NSTextField] {
            guard let view else { return [] }
            return ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }

        /// Clicks where the element was when it was read. The second click of two in one place
        /// has a count of two.
        func click(_ element: SpokenElement?, count: Int = 1) throws {
            let element = try #require(element)
            // An element can be read before its view is where a click finds it.
            window.contentView?.superview?.layoutSubtreeIfNeeded()
            let place = NSPoint(
                x: element.frame.midX - window.frame.minX,
                y: window.frame.height - (element.frame.midY - top)
            )
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: type,
                    location: place,
                    modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber,
                    context: nil,
                    eventNumber: 0,
                    clickCount: count,
                    pressure: 1
                )
                try NSApp.postEvent(#require(event), atStart: false)
            }
        }

        // MARK: What is in the window

        /// From the top left corner of the first screen, as an element's frame is measured.
        private var top: CGFloat {
            (NSScreen.screens.first?.frame.maxY ?? 0) - window.frame.maxY
        }

        var elements: [SpokenElement] {
            SpokenElement.all().filter { $0.frame.midX >= window.frame.minX }
        }

        func elements(_ identifier: String) -> [SpokenElement] {
            elements.filter { $0.identifier == identifier }
        }

        /// What is read first of each element with one of these identifiers: a text has only a
        /// value.
        func words(_ identifiers: String...) -> [String] {
            elements.filter { identifiers.contains($0.identifier ?? "") }
                .compactMap { $0.label ?? $0.value }
        }

        func hasInSight(_ element: SpokenElement) -> Bool {
            element.frame.minY >= top && element.frame.maxY <= top + window.frame.height
        }

        /// Fails with what the window came to instead.
        func expect<Value: Equatable>(
            _ expected: Value,
            sourceLocation: SourceLocation = #_sourceLocation,
            _ found: () throws -> Value
        ) throws {
            let limit = ContinuousClock.now + .seconds(30)
            var last = try found()
            while last != expected, ContinuousClock.now < limit {
                let soon = Date(timeIntervalSinceNow: 0.02)
                if let event = NSApp.nextEvent(
                    matching: .any, until: soon, inMode: .default, dequeue: true
                ) {
                    NSApp.sendEvent(event)
                }
                last = try found()
            }
            try #require(last == expected, sourceLocation: sourceLocation)
        }

        /// Kept in the test results.
        func keepPicture(named name: String) throws {
            let view = try #require(window.contentView?.superview)
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let image = try #require(bitmap.representation(using: .png, properties: [:]))
            Attachment.record(image, named: "\(name).png")
        }
    }
#endif
