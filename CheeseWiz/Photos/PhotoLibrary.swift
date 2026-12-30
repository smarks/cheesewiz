import Foundation

#if os(iOS)
    import Photos
#endif

/// The Photos app, as far as an export needs it. A test puts one of its own in its place.
struct PhotoLibrary: Sendable {
    /// Asks the reader the first time.
    let isOpenToThisApp: @Sendable () async -> Bool
    let add: @Sendable (URL) async throws -> Void

    #if os(iOS)
        /// Only adding is asked for. The app cannot look at what is in the library.
        static let system = PhotoLibrary {
            await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized
        } add: { file in
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: file, options: nil)
            }
        }
    #endif
}
