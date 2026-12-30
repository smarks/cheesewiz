import SwiftUI
import Testing

#if os(macOS)
    extension NSWindow {
        static func showing(
            _ root: some View,
            width: CGFloat = 640,
            height: CGFloat = 860
        ) -> NSWindow {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: root)
            window.makeKeyAndOrderFront(nil)
            window.contentView?.layoutSubtreeIfNeeded()
            return window
        }

        func press(_ key: Character) throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(
                    with: type,
                    location: .zero,
                    modifierFlags: key.isArrow ? [.function, .numericPad] : [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: windowNumber,
                    context: nil,
                    characters: String(key),
                    charactersIgnoringModifiers: String(key),
                    isARepeat: false,
                    keyCode: key.keyCode
                )
                try sendEvent(#require(event))
            }
        }

        /// Clicks the middle of the first element with this identifier.
        func click(_ identifier: String) throws {
            let element = try #require(SpokenElement.all().first { $0.identifier == identifier })
            let top = try #require(NSScreen.screens.first).frame.maxY
            let point = NSPoint(x: element.frame.midX, y: top - element.frame.midY)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: type,
                    location: convertPoint(fromScreen: point),
                    modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: windowNumber,
                    context: nil,
                    eventNumber: 0,
                    clickCount: 1,
                    pressure: 1
                )
                try NSApp.postEvent(#require(event), atStart: false)
            }
        }
    }

    extension Character {
        static let upArrow: Character = "\u{F700}"
        static let downArrow: Character = "\u{F701}"
        static let carriageReturn: Character = "\r"

        fileprivate var isArrow: Bool { self == .upArrow || self == .downArrow }

        /// The place of the key on the keyboard, for the keys that are known by it.
        fileprivate var keyCode: UInt16 {
            switch self {
            case .upArrow: 126
            case .downArrow: 125
            case .carriageReturn: 36
            default: 0
            }
        }
    }
#else
    extension UIWindow {
        /// As large as the screen, if no size is given.
        static func showing(_ root: some View, size: CGSize? = nil) throws -> UIWindow {
            let scenes = UIApplication.shared.connectedScenes
            let window = try UIWindow(
                windowScene: #require(scenes.compactMap { $0 as? UIWindowScene }.first)
            )
            if let size { window.frame.size = size }
            window.rootViewController = UIHostingController(rootView: root)
            window.makeKeyAndVisible()
            return window
        }
    }
#endif
