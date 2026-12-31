import CheeseWizCore
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

/// A photo's thumbnail, filling its place or shown whole in it. The full-size image is never
/// read for it.
///
/// A list goes on holding a photo that was destroyed on a screen over it until the book is
/// read again, and can be drawn before that. The photo's place is then empty.
struct PhotoThumbnail: View {
    let photo: Photo
    var contentMode = ContentMode.fill
    @State private var drawn: DrawnThumbnail?
    @Environment(\.theme) private var theme

    var body: some View {
        if photo.isDestroyed { emptyPlace } else { thumbnail }
    }

    private var emptyPlace: some View {
        RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
            .fill(theme.colors.rule.opacity(0.25))
    }

    private var thumbnail: some View {
        let drawn = drawn ?? ThumbnailCache.shared[photo.recordIdentifier]
        return Group {
            switch drawn {
            case .image(let image):
                Rectangle()
                    .fill(theme.colors.rule.opacity(0.25))
                    .overlay {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                            // What is cut off would still take presses.
                            .allowsHitTesting(false)
                    }
                    .clipShape(.rect(cornerRadius: theme.shapes.cornerRadius))
                    // Nor is it part of what VoiceOver outlines.
                    .contentShape(.accessibility, .rect)
            case .unreadable:
                EmptyFrame { Text(.photosUnreadable).quietText().minimumScaleFactor(0.5) }
            case nil: emptyPlace
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenName(isUnreadable: drawn?.isUnreadable == true)))
        .task(id: photo.recordIdentifier) {
            // It can be destroyed between the drawing and this.
            guard !photo.isDestroyed else { return }
            let drawn = await ThumbnailCache.shared.thumbnail(of: photo)
            // One that has scrolled away meanwhile would keep it.
            if !Task.isCancelled { self.drawn = drawn }
        }
        // A long gallery keeps the state of what has scrolled away. The cache has a limit.
        .onDisappear { self.drawn = nil }
    }

    /// With what the frame says in place of a picture that cannot be shown.
    private func spokenName(isUnreadable: Bool) -> String {
        guard isUnreadable else { return photo.spokenName }
        return [photo.spokenName, String(localized: .photosUnreadable)]
            .joined(separator: ". ")  // not displayed
    }
}

enum DrawnThumbnail {
    case image(CGImage)
    /// The photo came without a picture, or with one that cannot be read.
    case unreadable

    var isUnreadable: Bool {
        if case .unreadable = self { true } else { false }
    }
}

/// The thumbnails shown last, decoded. It is emptied when memory is short.
///
/// Not an `NSCache`: a full one was seen to keep the first forty photos of a long gallery and
/// let go of those in sight, which were then decoded again each time they came back.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private var thumbnails: [UUID: (thumbnail: DrawnThumbnail, byteCount: Int)] = [:]
    /// The one asked for last is at the end.
    private var order: [UUID] = []
    private var byteCount = 0
    /// About forty thumbnails.
    private let largestByteCount = 60_000_000
    private let decoder = ThumbnailDecoder()
    private let memoryIsShort = DispatchSource.makeMemoryPressureSource(
        eventMask: [.warning, .critical], queue: .main
    )

    private init() {
        memoryIsShort.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.letGo(downTo: 0) }
        }
        memoryIsShort.activate()
    }

    subscript(identifier: UUID) -> DrawnThumbnail? {
        guard let known = thumbnails[identifier] else { return nil }
        order.removeAll { $0 == identifier }
        order.append(identifier)
        return known.thumbnail
    }

    private func keep(_ thumbnail: DrawnThumbnail, of identifier: UUID, byteCount: Int) {
        // Two views can have asked for it at the same time.
        guard thumbnails[identifier] == nil else { return }
        letGo(downTo: largestByteCount - byteCount)
        thumbnails[identifier] = (thumbnail, byteCount)
        order.append(identifier)
        self.byteCount += byteCount
    }

    private func letGo(downTo limit: Int) {
        while byteCount > limit, !order.isEmpty {
            byteCount -= thumbnails.removeValue(forKey: order.removeFirst())?.byteCount ?? 0
        }
    }

    /// A photo's thumbnail never changes once the photo is made, so what is kept stays right.
    func thumbnail(of photo: Photo) async -> DrawnThumbnail {
        let identifier = photo.recordIdentifier
        if let known = self[identifier] { return known }
        var thumbnail = DrawnThumbnail.unreadable
        var byteCount = 0
        if let data = photo.thumbnail, let image = await decoder.decoded(data) {
            thumbnail = .image(image)
            byteCount = image.bytesPerRow * image.height
        }
        keep(thumbnail, of: identifier, byteCount: byteCount)
        return thumbnail
    }
}

/// Decodes one thumbnail after another on a queue of its own, and not on the threads that
/// Swift runs tasks on. Forty HEIC pictures decoded in as many tasks at once never returned.
/// Thumbnails are JPEGs, which have not been seen to do that, and are not put to the test.
private actor ThumbnailDecoder {
    private let queue = DispatchSerialQueue(label: "ThumbnailDecoder", qos: .userInitiated)  // not displayed

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    func decoded(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        // Decoded here and now, and not on the main thread when it is first drawn.
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, 0, options)
    }
}
