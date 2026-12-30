import Foundation
import ImageIO

/// What a stored original says about its photo.
///
/// The file is written from this list and from nothing else. A list of what to leave out would
/// let through the first field nobody had thought of, and with it a place, or the name of
/// somebody in the picture. Beside what is named here there are the date, its zone and the
/// artist, as `PhotoDetails` reads them, and the numbers of the `GainMap` of an HDR photo, two
/// of the maker's notes among them.
enum StoredMetadata {
    static func properties(of file: ImageFile, details: PhotoDetails) -> [CFString: Any] {
        func kept(_ keys: [CFString], of group: CFString) -> [CFString: Any] {
            let fields = file.properties[group] as? [CFString: Any] ?? [:]
            return fields.filter { keys.contains($0.key) }
        }
        var tiff = kept(
            [kCGImagePropertyTIFFMake, kCGImagePropertyTIFFModel, kCGImagePropertyTIFFCopyright],
            of: kCGImagePropertyTIFFDictionary
        )
        tiff[kCGImagePropertyTIFFArtist] = details.credit
        let exif = kept(
            [
                // The lens.
                kCGImagePropertyExifLensMake, kCGImagePropertyExifLensModel,
                kCGImagePropertyExifLensSpecification,
                // Exposure.
                kCGImagePropertyExifExposureTime, kCGImagePropertyExifFNumber,
                kCGImagePropertyExifExposureProgram, kCGImagePropertyExifISOSpeedRatings,
                kCGImagePropertyExifSensitivityType, kCGImagePropertyExifShutterSpeedValue,
                kCGImagePropertyExifApertureValue, kCGImagePropertyExifMaxApertureValue,
                kCGImagePropertyExifBrightnessValue, kCGImagePropertyExifExposureBiasValue,
                kCGImagePropertyExifExposureMode, kCGImagePropertyExifMeteringMode,
                kCGImagePropertyExifFlash, kCGImagePropertyExifFocalLength,
                kCGImagePropertyExifFocalLenIn35mmFilm, kCGImagePropertyExifDigitalZoomRatio,
                kCGImagePropertyExifSceneCaptureType, kCGImagePropertyExifCustomRendered,
                kCGImagePropertyExifCompositeImage,
                // Color. The color space itself goes with the picture.
                kCGImagePropertyExifWhiteBalance, kCGImagePropertyExifLightSource,
                kCGImagePropertyExifGainControl, kCGImagePropertyExifContrast,
                kCGImagePropertyExifSaturation, kCGImagePropertyExifSharpness,
            ],
            of: kCGImagePropertyExifDictionary
        )
        return [
            kCGImagePropertyOrientation: file.properties[kCGImagePropertyOrientation] ?? 1,
            kCGImagePropertyTIFFDictionary: tiff,
            kCGImagePropertyExifDictionary: exif.merging(details.exifDate) { $1 },
        ]
    }
}
