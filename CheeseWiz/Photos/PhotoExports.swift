import CheeseWizCore
import Foundation
import OSLog
import Observation

/// Hands the originals of chosen photos on: as files for the share sheet, or to the Photos
/// app. They are read one after another, and one that cannot be read does not stop the rest.
///
/// The open book holds it, and no gallery does. So an export goes on when its gallery is
/// left, the next waits for it, and what came of it is there wherever the reader is by then.
@MainActor
@Observable
final class PhotoExports {
    /// Where an export was asked for.
    struct Gallery {
        /// The record identifier of the cheese or the recipe.
        let page: UUID
        let name: String
        /// Another each time a gallery is opened.
        let visit: UUID
    }

    /// Photos being made ready, or waiting until those before them are.
    struct UnderWay: Identifiable {
        let id = UUID()
        fileprivate let page: UUID
        let name: String
        let count: Int
    }

    /// Files that are ready to be shared.
    struct Share: Identifiable {
        let id = UUID()
        fileprivate let visit: UUID
        let name: String
        let files: [URL]
        /// What the licenses ask to be told. Nil when all the photos are the reader's own.
        let credits: String?

        var items: [Any] { files + [credits].compactMap(\.self) }
    }

    /// What became of an export, until it is dismissed.
    struct Notice: Identifiable {
        let id = UUID()
        let message: String
        var reason: String?
        var isForSettings = false
    }

    /// Where the files are written, those of each export in a folder of their own.
    static let folder = URL.temporaryDirectory.appending(path: "ExportedPhotos")  // not displayed

    private(set) var underWay: [UnderWay] = []
    private(set) var shares: [Share] = []
    private(set) var notices: [Notice] = []
    @ObservationIgnored private let originals: PhotoOriginals
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var latest: Task<Void, Never>?

    init(of originals: PhotoOriginals, folder: URL) {
        self.originals = originals
        self.folder = folder
    }

    func isUnderWay(from gallery: Gallery) -> Bool {
        underWay.contains { $0.page == gallery.page }
    }

    /// The files to open the share sheet with, in the gallery they were asked for in.
    func share(askedForIn gallery: Gallery) -> Share? {
        shares.first { $0.visit == gallery.visit }
    }

    func dismiss(_ share: Share) {
        shares.removeAll { $0.id == share.id }
    }

    func dismiss(_ notice: Notice) {
        notices.removeAll { $0.id == notice.id }
    }

    /// The files stay when the share sheet has closed: the app they went to may still be
    /// reading them. `remove` takes them away at the next launch.
    @discardableResult
    func share(_ photos: [Photo], from gallery: Gallery) -> Task<Void, Never> {
        export(photos, from: gallery) { files in
            guard !files.written.isEmpty else { return Self.remove(files.folder) }
            self.shares.append(
                Share(
                    visit: gallery.visit, name: gallery.name, files: files.written.map(\.file),
                    credits: Self.credits(of: files.written)
                )
            )
        }
    }

    @discardableResult
    func add(
        _ photos: [Photo], from gallery: Gallery, to library: PhotoLibrary
    ) -> Task<Void, Never> {
        export(photos, from: gallery) { files in
            defer { Self.remove(files.folder) }
            guard !files.written.isEmpty else { return }
            guard await library.isOpenToThisApp() else {
                self.notices.append(
                    Notice(
                        message: String(localized: .photosNoAccess(gallery.name)),
                        reason: String(localized: .photosNoAccessReason),
                        isForSettings: true
                    )
                )
                return
            }
            var count = 0
            for (file, _) in files.written {
                do {
                    try await library.add(file)
                    count += 1
                } catch {
                    files.errors.append(error)
                }
            }
            if count > 0 {
                let message = String(localized: .photosAddedToPhotos(count, gallery.name))
                self.notices.append(Notice(message: message))
            }
        }
    }

    /// What came of making files of some photos.
    private final class Files {
        let folder: URL
        var written: [(file: URL, license: PhotoLicense?)] = []
        var errors: [any Error] = []

        init(in folder: URL) { self.folder = folder }
    }

    private func export(
        _ photos: [Photo], from gallery: Gallery, handOn: @escaping (Files) async -> Void
    ) -> Task<Void, Never> {
        // Read now, since a photo can be gone by the time its turn comes.
        let chosen = zip(photos, PhotoFileNames.names(for: photos.map(\.caption))).map {
            (photo: $0.recordIdentifier, license: $0.licensed, name: $1)
        }
        let export = UnderWay(page: gallery.page, name: gallery.name, count: photos.count)
        underWay.append(export)
        let earlier = latest
        let task = Task {
            await earlier?.value
            let files = Files(in: folder.appending(path: export.id.uuidString))
            do {
                try FileManager.default.createDirectory(
                    at: files.folder, withIntermediateDirectories: true
                )
                for (photo, license, name) in chosen {
                    do {
                        let file = try await originals.write(
                            photo, named: name, license: license, into: files.folder
                        )
                        files.written.append((file, license))
                    } catch {
                        files.errors.append(error)
                    }
                }
            } catch {
                files.errors = chosen.map { _ in error }
            }
            await handOn(files)
            if !files.errors.isEmpty { tell(of: files.errors, from: gallery) }
            underWay.removeAll { $0.id == export.id }
        }
        latest = task
        return task
    }

    private func tell(of errors: [any Error], from gallery: Gallery) {
        var reasons: [String] = []
        for reason in errors.map(\.photoReason) where !reasons.contains(reason) {
            reasons.append(reason)
        }
        notices.append(
            Notice(
                message: String(localized: .photosLeftOut(errors.count, gallery.name)),
                reason: reasons.joined(separator: " ")  // not displayed
            )
        )
    }

    private static func credits(of files: [(file: URL, license: PhotoLicense?)]) -> String? {
        let credits = files.compactMap { file, license in
            license.map { $0.credit(for: file.lastPathComponent) }
        }
        return credits.isEmpty ? nil : credits.joined(separator: "\n\n")  // not displayed
    }

    /// The system empties the temporary folder too, so files that stay are only logged.
    static func remove(_ folder: URL) {
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else {
            return
        }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            Logger(subsystem: "CheeseWiz", category: "Photo exports")  // not displayed
                .error("Exported files were not removed: \(error, privacy: .public)")  // not displayed
        }
    }
}

/// The names of the exported files, without their endings: the captions.
enum PhotoFileNames {
    static func names(for captions: [String]) -> [String] {
        var taken: Set<String> = []
        return captions.map { caption in
            let name = usable(caption)
            var number = 1
            var candidate = name
            // Case does not tell two files apart on most disks, and there ß is ss.
            while !taken.insert(candidate.folding(options: .caseInsensitive, locale: nil)).inserted {
                number += 1
                candidate = "\(name) \(number)"  // not displayed
            }
            return candidate
        }
    }

    /// A caption without what a file's name cannot hold, and no longer than one can be.
    private static func usable(_ caption: String) -> String {
        let parts = caption.components(
            separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)  // not displayed
        )
        var name = parts.joined(separator: " ")  // not displayed
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))  // not displayed
        while name.utf8.count > 200 { name.removeLast() }
        return name.isEmpty ? String(localized: .photosFileName) : name
    }
}

extension Error {
    /// Why the full-size picture of a photo is not to be had.
    var photoReason: String {
        switch self as? PhotoOriginalError {
        case .missing: String(localized: .photosReasonNotHere)
        case .unreadable: String(localized: .photosReasonOriginalUnreadable)
        case nil: localizedDescription
        }
    }
}
