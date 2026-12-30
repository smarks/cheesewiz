#if os(iOS)
    import AVFoundation
    import CheeseWizCore
    import SwiftUI
    import UniformTypeIdentifiers

    /// The camera, as far as adding a photo needs it. A UI test puts one of its own in its
    /// place, since a simulator has none.
    struct Camera {
        let isThere: Bool
        /// Asks the reader the first time.
        let isOpenToThisApp: () async -> Bool

        @MainActor static let system = Camera(
            isThere: UIImagePickerController.isSourceTypeAvailable(.camera)
        ) {
            await AVCaptureDevice.requestAccess(for: .video)
        }

        @MainActor static var current: Camera {
            #if DEBUG
                if let fixture = FixtureCamera.asked { return fixture.camera }
            #endif
            return .system
        }
    }

    extension View {
        /// Opens the camera, or tells that this app may not use it.
        func takesPhotos(
            from source: Binding<PhotoSource?>, refuse: @escaping () -> Void,
            add: @escaping (ChosenPhoto) -> Void
        ) -> some View {
            modifier(TakesPhotos(source: source, refuse: refuse, add: add))
        }
    }

    private struct TakesPhotos: ViewModifier {
        @Binding var source: PhotoSource?
        let refuse: () -> Void
        let add: (ChosenPhoto) -> Void
        @State private var isOpen = false

        func body(content: Content) -> some View {
            content
                .task(id: source) {
                    guard source == .camera else { return }
                    if await Camera.current.isOpenToThisApp() { isOpen = true } else { refuse() }
                    source = nil
                }
                .fullScreenCover(isPresented: $isOpen) {
                    #if DEBUG
                        if FixtureCamera.asked != nil { FixtureCamera.Screen(take: add) } else { screen }
                    #else
                        screen
                    #endif
                }
        }

        private var screen: some View { CameraScreen(take: add).ignoresSafeArea() }
    }

    /// The system's own camera screen. What it takes is not put in the Photos app, so the
    /// picture it hands over is the only one there is.
    private struct CameraScreen: UIViewControllerRepresentable {
        let take: (ChosenPhoto) -> Void
        @Environment(\.dismiss) private var dismiss

        func makeCoordinator() -> Coordinator { Coordinator(self) }

        func makeUIViewController(context: Context) -> UIImagePickerController {
            let controller = UIImagePickerController()
            controller.sourceType = .camera
            controller.delegate = context.coordinator
            return controller
        }

        func updateUIViewController(_ controller: UIImagePickerController, context: Context) {
            context.coordinator.screen = self
        }

        final class Coordinator: NSObject, UIImagePickerControllerDelegate,
            UINavigationControllerDelegate
        {
            var screen: CameraScreen

            init(_ screen: CameraScreen) { self.screen = screen }

            func imagePickerController(
                _ picker: UIImagePickerController,
                didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
            ) {
                if let picture = info[.originalImage] as? UIImage {
                    let details = info[.mediaMetadata] as? [CFString: Any] ?? [:]
                    screen.take(ChosenPhoto(taken: picture, details: details))
                }
                screen.dismiss()
            }

            func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
                screen.dismiss()
            }
        }
    }

    extension ChosenPhoto {
        /// A picture just taken, as the file it would be: with the way the device was held and
        /// with what the camera says of it. The date is added where the camera leaves it out.
        init(taken picture: UIImage, details: [CFString: Any], at moment: Date = .now) {
            let clock = DateFormatter()
            clock.locale = Locale(identifier: "en_US_POSIX")  // not displayed
            clock.dateFormat = "yyyy:MM:dd HH:mm:ss"  // not displayed
            let zone = DateFormatter()
            zone.locale = clock.locale
            zone.dateFormat = "xxx"  // not displayed
            let date: [CFString: Any] = [
                kCGImagePropertyExifDateTimeOriginal: clock.string(from: moment),
                kCGImagePropertyExifOffsetTimeOriginal: zone.string(from: moment),
            ]
            let exif = details[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
            var details = details
            details[kCGImagePropertyExifDictionary] = date.merging(exif) { $1 }
            details[kCGImagePropertyOrientation] = picture.imageOrientation.inFile.rawValue
            // ImageIO would believe an orientation in here before the one above.
            var tiff = details[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            tiff?[kCGImagePropertyTIFFOrientation] = nil
            details[kCGImagePropertyTIFFDictionary] = tiff
            // The app says that a photo taken here does not tell where, whatever the camera adds.
            details[kCGImagePropertyGPSDictionary] = nil
            // The best there is short of a far larger file: the book's own is made from it.
            details[kCGImageDestinationLossyCompressionQuality] = 0.95
            // Nothing else has it, and nothing changes it any more.
            nonisolated(unsafe) let written = details as CFDictionary
            self.init(name: nil, isOnlyCopy: true) {
                let output = NSMutableData()
                guard let image = picture.cgImage,
                    let destination = CGImageDestinationCreateWithData(
                        output, UTType.jpeg.identifier as CFString, 1, nil
                    )
                else { throw PhotoImportError.conversionFailed }
                CGImageDestinationAddImage(destination, image, written)
                guard CGImageDestinationFinalize(destination) else {
                    throw PhotoImportError.conversionFailed
                }
                return File(name: String(localized: .photosFileName), data: output as Data)
            }
        }
    }

    extension UIImage.Orientation {
        /// The same as a file has it, which counts the eight in another order.
        fileprivate var inFile: CGImagePropertyOrientation {
            switch self {
            case .up: .up
            case .down: .down
            case .left: .left
            case .right: .right
            case .upMirrored: .upMirrored
            case .downMirrored: .downMirrored
            case .leftMirrored: .leftMirrored
            case .rightMirrored: .rightMirrored
            @unknown default: .up
            }
        }
    }
#endif
