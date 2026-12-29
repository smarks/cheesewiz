import CoreGraphics
import Foundation
import ImageIO

/// The layer that brightens a photo on an HDR display: its pixels and the numbers they are
/// scaled by. Anything else that came with it stays behind.
struct GainMap {
    let kind: CFString
    let info: CFDictionary

    /// `nil` when one of its numbers cannot be right: a photo without its extra brightness is
    /// better than one with the wrong brightness.
    ///
    /// - Parameters:
    ///   - info: as ImageIO gives it.
    ///   - properties: those of the photo that the map belongs to.
    init?(kind: CFString, info: [CFString: Any], properties: [CFString: Any]) {
        let numbers = CGImageMetadataCreateMutable()
        for prefix in ["HDRGainMap", "HDRToneMap"] {
            let namespace = "http://ns.apple.com/\(prefix)/1.0/"
            CGImageMetadataRegisterNamespaceForPrefix(
                numbers, namespace as CFString, prefix as CFString, nil
            )
        }
        var isSound = true
        func keep(_ value: String, at path: String) {
            if let number = Double(value) {
                let isAllowed = Self.headrooms[path]?.contains(number) ?? number.isFinite
                isSound = isSound && isAllowed
            }
            CGImageMetadataSetValueWithPath(numbers, nil, path as CFString, value as CFString)
        }
        var hasHeadroom = false
        if let metadata = info[kCGImageAuxiliaryDataInfoMetadata] as CFTypeRef? {
            let options = [kCGImageMetadataEnumerateRecursively: true] as CFDictionary
            CGImageMetadataEnumerateTagsUsingBlock(
                metadata as! CGImageMetadata, nil, options
            ) { path, tag in
                if (path as String).wholeMatch(of: Self.numberPaths) != nil,
                    let value = CGImageMetadataTagCopyValue(tag) as? String,
                    Double(value) != nil || ["True", "False"].contains(value)
                {
                    keep(value, at: path as String)
                    if path as String == Self.headroomPath { hasHeadroom = true }
                }
                return true
            }
        }
        if kind == kCGImageAuxiliaryDataTypeHDRGainMap, !hasHeadroom,
            let headroom = Self.headroom(inNotesOf: properties)
        {
            // The version of the map that has the number itself.
            keep("131072", at: "HDRGainMap:HDRGainMapVersion")
            keep(String(headroom), at: Self.headroomPath)
        }
        guard isSound else { return nil }

        var kept: [CFString: Any] = [kCGImageAuxiliaryDataInfoMetadata: numbers]
        for key in [kCGImageAuxiliaryDataInfoData, kCGImageAuxiliaryDataInfoDataDescription] {
            kept[key] = info[key]
        }
        // By name, because a profile has room for text of its own.
        let space = (info[kCGImageAuxiliaryDataInfoColorSpace] as CFTypeRef?)
            .flatMap { ($0 as! CGColorSpace).name }.flatMap { CGColorSpace(name: $0) }
        kept[kCGImageAuxiliaryDataInfoColorSpace] = space
        self.kind = kind
        self.info = kept as CFDictionary
    }

    private static let headroomPath = "HDRGainMap:HDRGainMapHeadroom"

    /// What each format allows. Apple's number is how many times brighter than white the photo
    /// gets, 8 at most by its formula below. Those of the ISO standard are powers of two, which
    /// its files hold as fractions of 32-bit numbers without a sign.
    private static let headrooms: [String: ClosedRange<Double>] = [
        headroomPath: 1...8,
        "HDRToneMap:BaseHeadroom": 0...Double(UInt32.max),
        "HDRToneMap:AlternateHeadroom": 0...Double(UInt32.max),
    ]

    private static var numberPaths: Regex<AnyRegexOutput> {
        Regex(
            #/
            HDRGainMap:HDRGainMap(Version|Headroom)
            | HDRToneMap:(Version|BaseHeadroom|AlternateHeadroom|BaseColorIsWorkingColor)
            | HDRToneMap:ChannelMetadata\[[0-9]\]\.
                (GainMapMin|GainMapMax|Gamma|BaseOffset|AlternateOffset)
            /#
        )
    }

    /// How many times brighter than white the photo gets. Older iPhones have it only in the
    /// notes of their maker, as two numbers that Apple's article "Applying Apple HDR effect to
    /// your photos" tells how to read.
    private static func headroom(inNotesOf properties: [CFString: Any]) -> Double? {
        let notes = properties[kCGImagePropertyMakerAppleDictionary] as? [String: Any]
        // ImageIO shows a photo whose first note is zero no brighter than white.
        guard let first = notes?["33"] as? Double, let second = notes?["48"] as? Double,
            first != 0
        else { return nil }
        let stops =
            switch (first < 1, second <= 0.01) {
            case (true, true): -20 * second + 1.8
            case (true, false): -0.101 * second + 1.601
            case (false, true): -70 * second + 3
            case (false, false): -0.303 * second + 2.303
            }
        // Only a second note below zero gives more than the 8 allowed above.
        return min(pow(2, max(stops, 0)), 8)
    }
}
