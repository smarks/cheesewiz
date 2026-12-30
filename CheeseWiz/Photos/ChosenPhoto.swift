import CheeseWizCore
import CoreTransferable
import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A picture the reader has chosen and that is still to be read.
struct ChosenPhoto: Sendable {
    struct File: Sendable {
        let name: String
        let data: Data

        init(name: String, data: Data) {
            self.name = name
            self.data = data
        }

        /// The bytes stay on the disk until they are read, where the disk allows it, so that a
        /// file of any size can be looked at and turned away. They stay readable when the file
        /// is deleted, as one is that another app hands over.
        init(at address: URL) throws {
            name = address.lastPathComponent
            data = try Data(contentsOf: address, options: .mappedIfSafe)
        }
    }

    /// Nil when it is told only with the file, as the Photos picker does.
    let name: String?
    /// Whether it exists nowhere but in this app, as one that was just taken.
    let isOnlyCopy: Bool
    /// Off the main actor, since a file can be large, or still in iCloud.
    private let read: @Sendable () async throws -> File

    init(
        name: String?, isOnlyCopy: Bool = false, read: @escaping @Sendable () async throws -> File
    ) {
        self.name = name
        self.isOnlyCopy = isOnlyCopy
        self.read = read
    }

    /// The file, or an error as soon as this task is canceled: a download may never end, and
    /// not everything the system is asked for lets itself be called off.
    func file() async throws -> File {
        let (files, arrived) = Arrival.makeStream()
        let reading = Task {
            do {
                arrived.yield(try await read())
                arrived.finish()
            } catch {
                arrived.finish(throwing: error)
            }
        }
        defer { reading.cancel() }
        for try await file in files { return file }
        throw CancellationError()
    }

    // MARK: Where it comes from

    init(_ item: PhotosPickerItem) {
        self.init(name: nil) {
            do {
                if let picked = try await item.loadTransferable(type: PickedPhoto.self) {
                    return picked.file
                }
            } catch {
                throw ChosenPhotoError.notHandedOver(error)
            }
            throw ChosenPhotoError.notHandedOver(nil)
        }
    }

    init(_ address: URL, scope: SecurityScope = SecurityScope()) {
        self.init(name: address.lastPathComponent) {
            try await Self.file(at: address, scope: scope)
        }
    }

    /// Asks for the file through a coordinator, which has iCloud Drive download one that is
    /// not on the device.
    private static func file(at address: URL, scope: SecurityScope) async throws -> File {
        let isScoped = scope.enter(address)
        defer { if isScoped { scope.leave(address) } }
        // It may be called off from any thread, which its declaration does not say.
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        let intent = NSFileAccessIntent.readingIntent(with: address)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                coordinator.coordinate(with: [intent], queue: OperationQueue()) { refusal in
                    continuation.resume(
                        with: Result {
                            if let refusal { throw refusal }
                            return try File(at: intent.url)
                        }
                    )
                }
            }
        } onCancel: {
            coordinator.cancel()
        }
    }

    /// A picture that another app or device hands over. It is asked for here and now, because
    /// once a drop is over nothing more is given out.
    init(handedOver provider: NSItemProvider, isOnlyCopy: Bool = false) {
        let (files, arrived) = Arrival.makeStream()
        if let type = provider.registeredContentTypes.first(where: { $0.conforms(to: .image) }) {
            _ = provider.loadFileRepresentation(for: type) { address, _, error in
                arrived.finish(with: address, error)
            }
        } else {
            arrived.finish(throwing: PhotoImportError.unsupportedKind)
        }
        self.init(name: provider.suggestedName, isOnlyCopy: isOnlyCopy, arriving: files)
    }

    /// One whose file is on its way already. It is kept when it has come, since it comes once.
    init(name: String?, isOnlyCopy: Bool = false, arriving files: Arrival) {
        let arrival = Task {
            for try await file in files { return file }
            throw ChosenPhotoError.didNotArrive(nil)
        }
        self.init(name: name, isOnlyCopy: isOnlyCopy) { try await arrival.value }
    }

    typealias Arrival = AsyncThrowingStream<File, any Error>
}

extension ChosenPhoto.Arrival.Continuation {
    /// Hands on a file that another app or device has written, which may be deleted as soon as
    /// this returns.
    func finish(with address: URL?, _ error: (any Error)?) {
        do {
            guard error == nil, let address else { throw ChosenPhotoError.didNotArrive(error) }
            yield(try ChosenPhoto.File(at: address))
            finish()
        } catch {
            finish(throwing: ChosenPhotoError.didNotArrive(error))
        }
    }
}

/// The leave to read a file outside the app's own folders. A test watches it with one of its
/// own.
struct SecurityScope: Sendable {
    var enter: @Sendable (URL) -> Bool = { $0.startAccessingSecurityScopedResource() }
    var leave: @Sendable (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }
}

/// Each with what the system said was wrong, if it said anything.
enum ChosenPhotoError: Error {
    /// The Photos app gave no file.
    case notHandedOver((any Error)?)
    /// Nothing came of a drop, or of a picture sent from another device.
    case didNotArrive((any Error)?)

    var reason: LocalizedStringResource {
        switch self {
        case .notHandedOver: .photosReasonNotHandedOver
        case .didNotArrive: .photosReasonDidNotArrive
        }
    }
}

/// Received as a file and not as bare data, because only a file has a name.
struct PickedPhoto: Transferable {
    let file: ChosenPhoto.File

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            PickedPhoto(file: try ChosenPhoto.File(at: received.file))
        }
    }
}
