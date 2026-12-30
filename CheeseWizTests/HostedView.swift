import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers

#if os(macOS)
    typealias PlatformScrollView = NSScrollView
#else
    typealias PlatformScrollView = UIScrollView
#endif

/// A view of the app in a window of its own, for what only a view that is laid out can show.
@MainActor
final class HostedView {
    #if os(macOS)
        let window: NSWindow
        private var root: NSView? { window.contentView }
    #else
        let window: UIWindow
        private var root: UIView? { window }
    #endif

    init(_ view: some View, size: CGSize) throws {
        #if os(macOS)
            window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled],
                backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.makeKeyAndOrderFront(nil)
        #else
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            window = UIWindow(windowScene: try #require(scene))
            window.frame = CGRect(origin: .zero, size: size)
            window.rootViewController = UIHostingController(rootView: view)
            window.isHidden = false
        #endif
        layOut()
    }

    func close() {
        #if os(macOS)
            window.close()
        #else
            window.isHidden = true
            window.windowScene = nil
        #endif
    }

    func layOut() {
        #if os(macOS)
            root?.layoutSubtreeIfNeeded()
        #else
            root?.layoutIfNeeded()
        #endif
    }

    /// The window's content as it is drawn.
    func picture() throws -> CGImage {
        layOut()
        #if os(macOS)
            let content = try #require(window.contentView)
            let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: bitmap)
            return try #require(bitmap.cgImage)
        #else
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            return try #require(image.cgImage)
        #endif
    }

    /// Keeps the content as it is drawn in the test results, for looking at.
    func keepPicture(named name: String) throws {
        let output = NSMutableData()
        let png = UTType.png.identifier as CFString
        let file = try #require(CGImageDestinationCreateWithData(output, png, 1, nil))
        CGImageDestinationAddImage(file, try picture(), nil)
        try #require(CGImageDestinationFinalize(file))
        Attachment.record(output as Data, named: "\(name).png")
    }

    /// How much of the content is about this color, from 0 to 1.
    func share(of color: (red: Int, green: Int, blue: Int)) throws -> Double {
        let picture = try picture()
        let (width, height) = (picture.width / 4, picture.height / 4)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
        try #require(context).draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        let wanted = [color.red, color.green, color.blue]
        let count = stride(from: 0, to: pixels.count, by: 4).count { pixel in
            (0..<3).allSatisfy { abs(Int(pixels[pixel + $0]) - wanted[$0]) < 24 }
        }
        return Double(count) / Double(width * height)
    }

    func views<Kind: PlatformView>(_ kind: Kind.Type) -> [Kind] {
        Self.views(kind, in: root)
    }

    /// The views of a kind, the outermost first.
    static func views<Kind: PlatformView>(_ kind: Kind.Type, in root: PlatformView?) -> [Kind] {
        var found: [Kind] = []
        var level = [root].compactMap(\.self)
        while !level.isEmpty {
            found += level.compactMap { $0 as? Kind }
            level = level.flatMap(\.subviews)
        }
        return found
    }

    /// Goes on as soon as this is true. The limit is for a test that fails.
    func wait(until description: String, _ isTrue: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(30)
        while !isTrue() {
            try #require(ContinuousClock.now < limit, "never came true: \(description)")
            try await Task.sleep(for: .milliseconds(10))
            layOut()
        }
    }
}

extension PlatformScrollView {
    /// How much there is to scroll, how much of it shows, and where that begins.
    var heights: (content: CGFloat, shown: CGFloat, offset: CGFloat) {
        #if os(macOS)
            (documentView?.frame.height ?? 0, contentView.bounds.height, contentView.bounds.minY)
        #else
            (contentSize.height, bounds.height, contentOffset.y)
        #endif
    }

    func scroll(toOffset offset: CGFloat) {
        #if os(macOS)
            contentView.scroll(to: CGPoint(x: 0, y: offset))
            reflectScrolledClipView(contentView)
        #else
            setContentOffset(CGPoint(x: 0, y: offset), animated: false)
        #endif
    }
}
