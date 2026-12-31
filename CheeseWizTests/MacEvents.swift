#if os(macOS)
    import AppKit
    import SwiftUI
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
                // The app asks the window in front before its menus. An arrow key too goes to a
                // button that has it as its shortcut before it goes to the field with the cursor.
                if !key.modifiers.isDisjoint(with: [.command, .function]) {
                    if type == .keyDown, performKeyEquivalent(with: event) { return }
                    if key.modifiers.contains(.command) { continue }
                }
                sendEvent(event)
            }
        }

        func click(at point: CGPoint, count: Int = 1) throws {
            sendEvent(try mouse(.leftMouseDown, at: point, count: count))
            sendEvent(try mouse(.leftMouseUp, at: point, count: count))
        }

        func click(_ element: SpokenElement, at part: UnitPoint = .center) throws {
            let top = try #require(NSScreen.screens.first).frame.maxY
            let place = CGPoint(
                x: element.frame.minX + part.x * element.frame.width,
                y: top - element.frame.minY - part.y * element.frame.height
            )
            try click(at: convertPoint(fromScreen: place))
        }

        func mouse(_ type: NSEvent.EventType, at point: CGPoint, count: Int) throws -> NSEvent {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber,
                context: nil, eventNumber: 0, clickCount: count, pressure: 1
            )
            return try #require(event)
        }

        /// Clicks what is found once it stands still, as a reader would. A page can be read
        /// while it is still being arranged, and a letter typed in a name moves the buttons
        /// beside it: on a busy Mac a click sent at once lands where the button was.
        func clickAtRest(
            at part: UnitPoint = .center, _ find: () throws -> SpokenElement?
        ) async throws {
            var last: SpokenElement?
            var isAtRest = false
            try await wait {
                let found = try find()
                isAtRest = found != nil && found?.frame == last?.frame
                last = found
                return isAtRest
            }
            try click(#require(last), at: part)
        }

        /// Presses the pencil beside a text, the first with this identifier or the one that
        /// reads so, and gives the editor that then has the cursor behind the last letter.
        @discardableResult
        func edit(_ identifier: String, reading words: String? = nil) async throws -> NSTextView {
            func place() -> Int? {
                elements(identifier).firstIndex { words == nil || $0.value == words }
            }
            let holder = firstResponder
            try await clickAtRest {
                guard let place = place() else { return nil }
                let pencils = elements("edit-\(identifier)")
                return pencils.indices.contains(place) ? pencils[place] : nil
            }
            var opened: NSTextView?
            try await wait {
                guard firstResponder !== holder, let editor = firstResponder as? NSTextView
                else { return false }
                opened = editor
                let end = NSRange(location: (editor.string as NSString).length, length: 0)
                return editor.selectedRange() == end && !elements("finish-\(identifier)").isEmpty
            }
            // `FocusState`, by which a screen lets go of the arrow keys, follows the cursor of
            // the window a moment later. No hand is as fast as a test.
            for _ in 1...3 {
                try await Task.sleep(for: .milliseconds(50))
                layoutIfNeeded()
            }
            return try #require(opened)
        }

        func elements(_ identifier: String) -> [SpokenElement] {
            SpokenElement.all(in: self).filter { $0.identifier == identifier }
        }
    }
#endif
