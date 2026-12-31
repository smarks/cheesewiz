import CheeseWizCore
import OSLog
import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Adds the pictures that are dropped here, on the Mac and on iPad, and shows that it
    /// would while they are held over it.
    func takesDroppedPhotos(for owner: PhotoOwner, in book: OpenBook) -> some View {
        modifier(TakesDroppedPhotos(owner: owner, book: book))
    }
}

private struct TakesDroppedPhotos: ViewModifier {
    let owner: PhotoOwner
    let book: OpenBook
    @State private var isHeldOver = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let outlined = content.overlay {
            RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                .strokeBorder(theme.colors.accent, lineWidth: isHeldOver ? 4 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        // What is held over it as it is disabled may never be said to have left.
        .onChange(of: isEnabled) { isHeldOver = false }
        #if os(macOS)
            outlined.overlay { DropTarget(isHeldOver: $isHeldOver, take: add) }
        #else
            // Whatever it is, so that what is no picture is told and not just turned away.
            let types: [UTType] = UIDevice.current.userInterfaceIdiom == .pad ? [.item] : []
            // Where there is nothing between its parts too.
            outlined.contentShape(.rect).onDrop(of: types, isTargeted: $isHeldOver) { providers in
                add(providers.map { ChosenPhoto(handedOver: $0) })
                return true
            }
        #endif
    }

    private func add(_ photos: [ChosenPhoto]) {
        book.photoImports.add(photos, to: owner, in: book)
    }
}

#if os(macOS)
    /// SwiftUI's own `onDrop` gave nothing for a picture that comes with its address on the
    /// web, as from Safari, when the address ends in .jpg: it takes that for a file's.
    private struct DropTarget: NSViewRepresentable {
        @Binding var isHeldOver: Bool
        let take: ([ChosenPhoto]) -> Void

        func makeNSView(context: Context) -> DropView { DropView() }

        func updateNSView(_ view: DropView, context: Context) {
            view.holdOver = { isHeldOver = $0 }
            view.take = take
            view.takesDrops = context.environment.isEnabled
        }
    }

    final class DropView: NSView {
        fileprivate(set) var holdOver: (Bool) -> Void = { _ in }
        fileprivate(set) var take: ([ChosenPhoto]) -> Void = { _ in }
        /// AppKit does not ask whether a view can be seen or clicked before it gives it a drop.
        fileprivate(set) var takesDrops = false {
            didSet {
                guard takesDrops != oldValue else { return }
                if takesDrops { register() } else { unregisterDraggedTypes() }
            }
        }

        init() { super.init(frame: .zero) }

        private func register() {
            let promised = NSFilePromiseReceiver.readableDraggedTypes
            registerForDraggedTypes(
                promised.map { NSPasteboard.PasteboardType($0) } + [.fileURL] + Self.pictures
            )
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        private static let pictures: [NSPasteboard.PasteboardType] = [.png, .tiff]

        /// It lies over what it takes drops for, and clicks go through it.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draggingEntered(_ drag: any NSDraggingInfo) -> NSDragOperation {
            holdOver(true)
            return .copy
        }

        override func draggingExited(_ drag: (any NSDraggingInfo)?) { holdOver(false) }

        override func performDragOperation(_ drag: any NSDraggingInfo) -> Bool {
            holdOver(false)
            let photos = Self.photos(on: drag.draggingPasteboard)
            take(photos)
            return !photos.isEmpty
        }

        /// Promised files first, which is how Photos and Safari give theirs, then files as they
        /// are, and last a picture that is no file.
        private static func photos(on pasteboard: NSPasteboard) -> [ChosenPhoto] {
            let files = pasteboard.readObjects(
                forClasses: [NSFilePromiseReceiver.self, NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            )
            if let files, !files.isEmpty {
                lazy var folder = Result { try PromisedFiles() }
                return files.compactMap { file in
                    switch file {
                    case let promise as NSFilePromiseReceiver: ChosenPhoto(promise, into: folder)
                    case let address as URL: ChosenPhoto(address)
                    default: nil
                    }
                }
            }
            guard let data = pictures.lazy.compactMap(pasteboard.data(forType:)).first else {
                return []
            }
            let name = String(localized: .photosFileName)
            return [ChosenPhoto(name: name) { ChosenPhoto.File(name: name, data: data) }]
        }
    }

    /// The folder that other apps write promised files to. It goes when the last has been read.
    private final class PromisedFiles: Sendable {
        let folder = URL.temporaryDirectory
            .appending(path: "PromisedPhotos-\(UUID().uuidString)")  // not displayed

        init() throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        deinit {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                Logger(subsystem: "CheeseWiz", category: "Dropped photos")  // not displayed
                    .error("Files were left behind: \(error, privacy: .public)")  // not displayed
            }
        }
    }

    extension ChosenPhoto {
        /// The file is called in at once: a promise is kept only during its drop.
        fileprivate init(_ promise: NSFilePromiseReceiver, into place: Result<PromisedFiles, any Error>) {
            let (files, arrived) = Arrival.makeStream()
            switch place {
            case .success(let place):
                promise.receivePromisedFiles(
                    atDestination: place.folder, options: [:], operationQueue: OperationQueue()
                ) { address, error in
                    // Holds on to the folder until the file has been opened.
                    withExtendedLifetime(place) { arrived.finish(with: address, error) }
                }
            case .failure(let error): arrived.finish(throwing: error)
            }
            self.init(name: nil, arriving: files)
        }
    }
#endif
