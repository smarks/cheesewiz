import CoreGraphics
import Foundation
import ImageIO

/// The layer that brightens a photo on an HDR display: its pixels and the numbers they are
/// scaled by. Anything else that came with it stays behind.
struct GainMap {
    let kind: CFString
    let info: CFDictionary
    /// Two of the maker's notes: how bright an iPhone photo gets can depend on them. They are
    /// kept as they came, because the system should decide what they mean, not the app, and
    /// versions of the system differ in that.
    let notes: [String: Double]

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
        if let metadata = info[kCGImageAuxiliaryDataInfoMetadata] as CFTypeRef? {
            let options = [kCGImageMetadataEnumerateRecursively: true] as CFDictionary
            CGImageMetadataEnumerateTagsUsingBlock(
                metadata as! CGImageMetadata, nil, options
            ) { path, tag in
                guard (path as String).wholeMatch(of: Self.numberPaths) != nil,
                    let value = CGImageMetadataTagCopyValue(tag) as? String,
                    Double(value) != nil || ["True", "False"].contains(value)
                else { return true }
                if let number = Double(value) {
                    let isAllowed =
                        Self.headrooms[path as String]?.contains(number) ?? number.isFinite
                    isSound = isSound && isAllowed
                }
                CGImageMetadataSetValueWithPath(numbers, nil, path, value as CFString)
                return true
            }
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
        // The ISO standard's kind has all its numbers in the map.
        let isApples = kind == kCGImageAuxiliaryDataTypeHDRGainMap
        let makerNotes = properties[kCGImagePropertyMakerAppleDictionary] as? [String: Any]
        notes = (isApples ? makerNotes ?? [:] : [:]).filter { ["33", "48"].contains($0.key) }
            .compactMapValues { $0 as? Double }.filter { $0.value.isFinite }
    }

    /// What each format allows. Apple's number is how many times brighter than white the photo
    /// gets, 8 at most by the formula in its article "Applying Apple HDR effect to your photos".
    /// Those of the ISO standard are powers of two, which its files hold as fractions of 32-bit
    /// numbers without a sign.
    private static let headrooms: [String: ClosedRange<Double>] = [
        "HDRGainMap:HDRGainMapHeadroom": 1...8,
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
}
