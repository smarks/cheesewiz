#if os(macOS)
    import AppKit
    import Testing

    /// A key as the keyboard sends it.
    struct PressedKey {
        let characters: String
        let code: UInt16
        var modifiers: NSEvent.ModifierFlags = []

        static let left = PressedKey(
            characters: "\u{F702}", code: 123, modifiers: [.numericPad, .function]
        )
        static let right = PressedKey(
            characters: "\u{F703}", code: 124, modifiers: [.numericPad, .function]
        )
        static let escape = PressedKey(characters: "\u{1B}", code: 53)
        static let enter = PressedKey(characters: "\r", code: 36)
        static let space = PressedKey(characters: " ", code: 49)
        static let delete = PressedKey(characters: "\u{7F}", code: 51)
        static let letterX = PressedKey(characters: "x", code: 7)
        static let selectAll = PressedKey(characters: "a", code: 0, modifiers: .command)
    }

    /// What the reader's hands do in a window, and what is found there.
    extension NSWindow {
        func press(_ key: PressedKey) throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: key.modifiers,
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: windowNumber, context: nil, characters: key.characters,
                        charactersIgnoringModifiers: key.characters, isARepeat: false,
                        keyCode: key.code
                    )
                )
                if key.modifiers.contains(.command) {
                    // The app asks the window in front before its menus.
                    if type == .keyDown { _ = performKeyEquivalent(with: event) }
                } else {
                    sendEvent(event)
                }
            }
        }

        func click(at point: CGPoint, count: Int = 1) throws {
            sendEvent(try mouse(.leftMouseDown, at: point, count: count))
            sendEvent(try mouse(.leftMouseUp, at: point, count: count))
        }

        func click(_ element: SpokenElement) throws {
            let top = try #require(NSScreen.screens.first).frame.maxY
            let middle = CGPoint(x: element.frame.midX, y: top - element.frame.midY)
            try click(at: convertPoint(fromScreen: middle))
        }

        func mouse(_ type: NSEvent.EventType, at point: CGPoint, count: Int) throws -> NSEvent {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber,
                context: nil, eventNumber: 0, clickCount: count, pressure: 1
            )
            return try #require(event)
        }

        func elements(_ identifier: String) -> [SpokenElement] {
            SpokenElement.all(in: self).filter { $0.identifier == identifier }
        }
    }
#endif
