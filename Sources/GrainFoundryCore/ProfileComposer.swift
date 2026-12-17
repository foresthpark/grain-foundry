import Foundation
import simd

public enum GamutPolicy: String, Sendable, CaseIterable {
    /// Carry the out-of-sRGB residual through the look unchanged (keeps camera gamut).
    case extend
    /// Clip to sRGB before the look; out-of-gamut colours collapse onto the sRGB boundary.
    case clip
}

/// How new CLUT nodes are filled when resampling the base grid. Resampling preserves the camera transform
/// exactly only when this matches the interpolation of the CMM that renders the profile.
public enum CLUTResampling: String, Sendable, CaseIterable {
    /// Matches ColorSync (measured: max ΔE00 0.008 vs native at 65³).
    case trilinear
    /// Matches LittleCMS's 3D 16-bit default; max ΔE00 1.35 vs native under ColorSync.
    case tetrahedral
}

public struct ComposeReport: Sendable {
    public let gamut: GamutPolicy
    /// Nodes evaluated; 0 at 0% strength, where the CLUT is copied untouched.
    public let nodes: Int
    public let outOfGamutNodes: Int
    public let clampedLabCodes: Int
    public let nodesWithClampedCodes: Int
}

/// Bakes a Hald look into each A2Bx CLUT of a camera profile:
/// Lab -> XYZ -> linear sRGB -> encoded sRGB -> look -> linear sRGB -> XYZ -> Lab.
/// Input curves, output curves, private tags and everything else stay byte-identical.
public enum ProfileComposer {
    /// `extend` would carry out-of-sRGB chroma past a B&W look, so monochrome looks clip by default.
    public static func defaultGamut(for look: HaldCLUT) -> GamutPolicy {
        look.isMonochrome ? .clip : .extend
    }

    /// The largest grid an mft2 tag can declare.
    public static let maxGridPoints = 255

    /// Default CLUT resolution for composed profiles. Measured on X100VI it halves the off-grid error of the native 33³
    /// grid, Capture One 16.9 renders it identically to the native profile, and 129³ looked no different (docs/validation.md).
    public static let defaultGridPoints = 65

    /// nil -> at 0% keep the base grid (byte-identical transform); otherwise at least `defaultGridPoints`, never downsampling.
    static func resolvedGrid(_ requested: Int?, base: Int, strengthPercent: Int) -> Int {
        requested ?? (strengthPercent == 0 ? base : max(defaultGridPoints, base))
    }

    /// - Parameter gridPoints: resample each CLUT to exactly this many points per axis (nil: see `resolvedGrid`).
    ///   New nodes interpolate the base CLUT in its post-input-curve coordinates using `resampling`.
    public static func compose(
        base: ICCProfile,
        look: HaldCLUT,
        strengthPercent: Int,
        gamut requestedGamut: GamutPolicy? = nil,
        gridPoints: Int? = nil,
        resampling: CLUTResampling = .trilinear,
        description: String,
        lookCredit: String
    ) throws -> (bytes: [UInt8], report: ComposeReport) {
        guard (0...100).contains(strengthPercent) else { throw FoundryError.invalidStrength(strengthPercent) }
        if let gridPoints, !(2...maxGridPoints).contains(gridPoints) {
            throw FoundryError.unsupportedICC("grid of \(gridPoints) points (2...\(maxGridPoints))")
        }
        let gamut = requestedGamut ?? defaultGamut(for: look)
        let strength = Double(strengthPercent) / 100
        var payloads = [Int: [UInt8]]()
        var nodes = 0, outOfGamut = 0, clampedCodes = 0, clampedNodes = 0

        for lut in base.transforms {
            let target = resolvedGrid(gridPoints, base: lut.gridPoints, strengthPercent: strengthPercent)
            // At 0% on the original grid the transform bytes are kept exactly; only the description changes.
            if strengthPercent == 0 && target == lut.gridPoints { continue }

            let g = lut.gridPoints
            let baseCode = { (r: Int, gi: Int, b: Int) -> SIMD3<Double> in
                let at = lut.clutOffset + 6 * ((r * g + gi) * g + b)  // ICC CLUT: first input (red) varies slowest
                return SIMD3(Double(readBE16(base.bytes, at)), Double(readBE16(base.bytes, at + 2)), Double(readBE16(base.bytes, at + 4)))
            }
            let scale = Double(g - 1) / Double(target - 1)
            var clut = [UInt8]()
            clut.reserveCapacity(6 * target * target * target)
            for r in 0..<target {
                for gi in 0..<target {
                    for b in 0..<target {
                        let point = SIMD3(Double(r), Double(gi), Double(b)) * scale
                        let code = switch (target == g, resampling) {
                        case (true, _): baseCode(r, gi, b)
                        case (false, .trilinear): trilinear(point, gridPoints: g, node: baseCode)
                        case (false, .tetrahedral): tetrahedral(point, gridPoints: g, node: baseCode)
                        }
                        let result = applyLook(look, to: ColorMath.decodeV2Lab(code), strength: strength, gamut: gamut)
                        guard result.lab.x.isFinite, result.lab.y.isFinite, result.lab.z.isFinite else {
                            throw FoundryError.validationFailed("non-finite Lab for node \(code)")
                        }
                        let encoded = ColorMath.encodeV2Lab(result.lab)
                        for value in [encoded.code.x, encoded.code.y, encoded.code.z] { clut += [UInt8(value >> 8), UInt8(value & 0xFF)] }
                        nodes += 1
                        if result.outOfGamut { outOfGamut += 1 }
                        clampedCodes += encoded.clampedChannels
                        if encoded.clampedChannels > 0 { clampedNodes += 1 }
                    }
                }
            }
            var header = Array(base.bytes[lut.tagOffset..<lut.clutOffset])  // type, channels, grid, matrix, input curves
            header[10] = UInt8(target)
            payloads[lut.tagOffset] = header + clut + base.bytes[lut.outputTablesOffset..<lut.outputTablesOffset + 6 * lut.outputEntries]
        }

        // Capture One's own notice stays first: the file still carries its data, and its rights still apply.
        let modification = "Modified with Grain Foundry, which applied the film look to this camera profile. Third-party rights remain."
        let copyright = [base.copyright, lookCredit, modification].compactMap { $0 }.joined(separator: " | ")
        let output = ICCWriter.rebuild(base.bytes, tags: base.tags, payloads: payloads, description: description, copyright: copyright)
        let report = ComposeReport(
            gamut: gamut, nodes: nodes, outOfGamutNodes: outOfGamut, clampedLabCodes: clampedCodes, nodesWithClampedCodes: clampedNodes)
        return (output, report)
    }

    /// The look applied to one PCS colour, in unbounded Lab units.
    public static func applyLook(
        _ look: HaldCLUT, to lab: SIMD3<Double>, strength: Double, gamut: GamutPolicy
    ) -> (lab: SIMD3<Double>, outOfGamut: Bool) {
        let linear = ColorMath.xyzToLinearSRGB * ColorMath.labToXYZ(lab)
        let clipped = linear.clamped(lowerBound: .zero, upperBound: .one)
        let encoded = clipped.map(ColorMath.srgbEncode)
        let mixed = encoded + strength * (look.apply(encoded) - encoded)
        var mixedLinear = mixed.map(ColorMath.srgbDecode)
        if gamut == .extend { mixedLinear += linear - clipped }
        return (ColorMath.xyzToLab(ColorMath.linearSRGBToXYZ * mixedLinear), linear != clipped)
    }
}
extension SIMD3 where Scalar == Double {
    func map(_ transform: (Double) -> Double) -> SIMD3<Double> {
        SIMD3(transform(x), transform(y), transform(z))
    }
}
