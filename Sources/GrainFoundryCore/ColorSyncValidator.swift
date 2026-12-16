@preconcurrency import ColorSync
import Foundation

/// Independent check of a generated profile: ColorSync must load it, verify it,
/// and build a working transform to Lab that yields finite values.
public enum ColorSyncValidator {
    public static func validate(_ bytes: [UInt8]) throws {
        guard let profile = ColorSyncProfileCreate(Data(bytes) as CFData, nil)?.takeRetainedValue() else {
            throw FoundryError.validationFailed("ColorSync could not load the profile")
        }
        var errors: Unmanaged<CFError>?
        guard ColorSyncProfileVerify(profile, &errors, nil) else {
            let reason = errors.map { "\($0.takeRetainedValue())" } ?? "unknown"
            throw FoundryError.validationFailed("ColorSync verification: \(reason)")
        }
        let lab = try convertToLab(profile, rgb: [0, 0, 0, 0.18, 0.18, 0.18, 0.5, 0.5, 0.5, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 0, 1])
        guard lab.allSatisfy(\.isFinite) else { throw FoundryError.validationFailed("ColorSync transform produced non-finite Lab") }
    }

    /// Converts interleaved float RGB samples through `profile` to D50 Lab (L 0...100).
    public static func convertToLab(_ profile: ColorSyncProfile, rgb: [Float]) throws -> [Float] {
        guard let labProfile = ColorSyncProfileCreateWithName(kColorSyncGenericLabProfile.takeUnretainedValue())?.takeRetainedValue() else {
            throw FoundryError.validationFailed("generic Lab profile unavailable")
        }
        let intent = kColorSyncRenderingIntentRelative.takeUnretainedValue()
        let sequence: [[String: Any]] = [
            [kColorSyncProfile.takeUnretainedValue() as String: profile, kColorSyncRenderingIntent.takeUnretainedValue() as String: intent,
             kColorSyncTransformTag.takeUnretainedValue() as String: kColorSyncTransformDeviceToPCS.takeUnretainedValue()],
            [kColorSyncProfile.takeUnretainedValue() as String: labProfile, kColorSyncRenderingIntent.takeUnretainedValue() as String: intent,
             kColorSyncTransformTag.takeUnretainedValue() as String: kColorSyncTransformPCSToDevice.takeUnretainedValue()],
        ]
        guard let transform = ColorSyncTransformCreate(sequence as CFArray, nil)?.takeRetainedValue() else {
            throw FoundryError.validationFailed("ColorSync could not build a transform")
        }
        let pixels = rgb.count / 3
        var source = rgb
        var output = [Float](repeating: .nan, count: rgb.count)
        let bytesPerRow = pixels * 3 * MemoryLayout<Float>.size
        let ok = ColorSyncTransformConvert(
            transform, pixels, 1,
            &output, kColorSync32BitFloat, ColorSyncDataLayout(kColorSyncAlphaNone.rawValue), bytesPerRow,
            &source, kColorSync32BitFloat, ColorSyncDataLayout(kColorSyncAlphaNone.rawValue), bytesPerRow, nil)
        guard ok else { throw FoundryError.validationFailed("ColorSync conversion failed") }
        // ColorSync's float Lab is the v2 16-bit encoding scaled to 0...1; convert to L*a*b* units.
        return output.enumerated().map { index, value in
            let code = Double(value) * 65535
            return Float(index % 3 == 0 ? code / 652.8 : code / 256 - 128)
        }
    }
}
