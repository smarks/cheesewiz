#if os(macOS)
    import AppKit
    import Testing

    /// One element of the app as VoiceOver and UI tests find it on the Mac.
    ///
    /// It is asked for here, inside the app, and not through `AXUIElement` as another app
    /// would: while the display sleeps or the Mac is locked, the Mac answers such a question
    /// with the app itself in place of each window.
    struct SpokenElement {
        let role: String?
        let identifier: String?
        let label: String?
        let value: String?
        /// Measured from the top left corner of the first screen.
        let frame: CGRect

        /// Every element in the app's windows, the front window's first, or those of one window:
        /// tests that run at the same time have windows of their own.
        @MainActor
        static func all(in window: NSWindow? = nil) -> [SpokenElement] {
            askFromOutside()
            // The app is no part of its windows, though something in one may name it as a
            // child.
            var met: Met = [ObjectIdentifier(NSApp): NSApp]
            return NSApp.windows
                .filter { $0.isVisible && (window == nil || $0 === window) }
                .sorted { $0.orderedIndex < $1.orderedIndex }
                .flatMap { elements(from: $0, met: &met) }
        }

        /// SwiftUI makes no elements until something has asked the app for one the way another
        /// app does. VoiceOver asks, and so do other apps that read the screen; on GitHub's Macs
        /// nothing does.
        private static func askFromOutside() {
            var role: CFTypeRef?
            let answer = AXUIElementCopyAttributeValue(
                AXUIElementCreateApplication(getpid()), kAXRoleAttribute as CFString, &role
            )
            #expect(answer == .success)
        }

        /// The objects met so far, kept so that no other can come to have the same identifier.
        private typealias Met = [ObjectIdentifier: NSObject]

        /// This element and all below it, except those met before: elements can go round.
        @MainActor
        private static func elements(from object: NSObject, met: inout Met) -> [SpokenElement] {
            guard met.updateValue(object, forKey: ObjectIdentifier(object)) == nil else {
                return []
            }
            let children = read("accessibilityChildren", of: object) as? [Any] ?? []
            return [SpokenElement(object)]
                + children.compactMap { $0 as? NSObject }
                .flatMap { elements(from: $0, met: &met) }
        }

        @MainActor
        private init(_ object: NSObject) {
            role = Self.read("accessibilityRole", of: object) as? String
            identifier = Self.read("accessibilityIdentifier", of: object) as? String
            label = Self.read("accessibilityLabel", of: object) as? String
            value = Self.read("accessibilityValue", of: object) as? String
            let fromBelow = Self.read("accessibilityFrame", of: object) as? CGRect ?? .zero
            let top = NSScreen.screens.first?.frame.maxY ?? 0
            frame = CGRect(
                origin: CGPoint(x: fromBelow.minX, y: top - fromBelow.maxY),
                size: fromBelow.size
            )
        }

        /// By name, because SwiftUI's elements answer as `NSAccessibilityProtocol` asks and do
        /// not declare it.
        @MainActor
        private static func read(_ property: String, of object: NSObject) -> Any? {
            guard object.responds(to: NSSelectorFromString(property)) else { return nil }
            return object.value(forKey: property)
        }
    }
#endif
