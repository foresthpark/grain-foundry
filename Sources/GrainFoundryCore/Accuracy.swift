@preconcurrency import ColorSync
import Foundation

/// Measures what baking a look into the camera CLUT costs between grid nodes:
/// direct = look(native(rgb)), baked = composed(rgb), both rendered by ColorSync.
public enum Accuracy {
    public struct Sample: Sendable {
        public let cameraRGB: SIMD3<Double>
        public let direct: SIMD3<Double>
        public let baked: SIMD3<Double>
        public let deltaE00: Double
        /// The native colour fits in sRGB, so the look applies without a gamut policy.
        public let inGamut: Bool
    }

    public struct Stats: Sendable {
        public let count: Int, mean: Double, median: Double, p95: Double, p99: Double, max: Double

        public init(_ values: [Double]) {
            let sorted = values.sorted()
            func percentile(_ p: Double) -> Double { sorted.isEmpty ? .nan : sorted[min(sorted.count - 1, Int(p * Double(sorted.count)))] }
            count = sorted.count
            mean = sorted.isEmpty ? .nan : sorted.reduce(0, +) / Double(sorted.count)
            median = percentile(0.5)
            p95 = percentile(0.95)
            p99 = percentile(0.99)
            max = sorted.last ?? .nan
        }
    }

    public static func measure(
        native: ICCProfile, baked: [UInt8], look: HaldCLUT, strengthPercent: Int, gamut: GamutPolicy, cameraRGB: [SIMD3<Double>]
    ) throws -> [Sample] {
        let nativeLab = try lab(of: native.bytes, cameraRGB)
        let bakedLab = try lab(of: baked, cameraRGB)
        let strength = Double(strengthPercent) / 100
        return cameraRGB.indices.map { i in
            let result = ProfileComposer.applyLook(look, to: nativeLab[i], strength: strength, gamut: gamut)
            let direct = strengthPercent == 0 ? nativeLab[i] : result.lab
            return Sample(cameraRGB: cameraRGB[i], direct: direct, baked: bakedLab[i],
                          deltaE00: deltaE2000(direct, bakedLab[i]), inGamut: !result.outOfGamut)
        }
    }

    static func lab(of profileBytes: [UInt8], _ rgb: [SIMD3<Double>]) throws -> [SIMD3<Double>] {
        guard let profile = ColorSyncProfileCreate(Data(profileBytes) as CFData, nil)?.takeRetainedValue() else {
            throw FoundryError.validationFailed("ColorSync could not load the profile")
        }
        let flat = try ColorSyncValidator.convertToLab(profile, rgb: rgb.flatMap { [Float($0.x), Float($0.y), Float($0.z)] })
        return rgb.indices.map { SIMD3(Double(flat[3 * $0]), Double(flat[3 * $0 + 1]), Double(flat[3 * $0 + 2])) }
    }

    /// Deterministic camera RGB: a 256-step gray ramp, then uniform samples from a SplitMix64 stream.
    public static func cameraSamples(count: Int, seed: UInt64) -> [SIMD3<Double>] {
        var state = seed
        func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
        let ramp = (0..<256).map { SIMD3(repeating: Double($0) / 255) }
        return ramp + (0..<max(0, count - ramp.count)).map { _ in SIMD3(next(), next(), next()) }
    }

    /// CIEDE2000 (Sharma, Wu & Dalal 2005).
    public static func deltaE2000(_ lab1: SIMD3<Double>, _ lab2: SIMD3<Double>) -> Double {
        let radians = Double.pi / 180
        let (l1, a1, b1) = (lab1.x, lab1.y, lab1.z), (l2, a2, b2) = (lab2.x, lab2.y, lab2.z)
        let chromaMean = (hypot(a1, b1) + hypot(a2, b2)) / 2
        let pow25to7 = pow(25.0, 7.0)
        let g = 0.5 * (1 - (pow(chromaMean, 7.0) / (pow(chromaMean, 7.0) + pow25to7)).squareRoot())
        let a1p = (1 + g) * a1, a2p = (1 + g) * a2
        let c1p = hypot(a1p, b1), c2p = hypot(a2p, b2)
        func hue(_ b: Double, _ a: Double) -> Double {
            guard a != 0 || b != 0 else { return 0 }
            let degrees = atan2(b, a) / radians
            return degrees < 0 ? degrees + 360 : degrees
        }
        let h1p = hue(b1, a1p), h2p = hue(b2, a2p)
        let chromaProductIsZero = c1p * c2p == 0

        var dhp = h2p - h1p
        if chromaProductIsZero { dhp = 0 } else if dhp > 180 { dhp -= 360 } else if dhp < -180 { dhp += 360 }
        let dLp = l2 - l1, dCp = c2p - c1p
        let dHp = 2 * (c1p * c2p).squareRoot() * sin(dhp / 2 * radians)

        let lMean = (l1 + l2) / 2, cMean = (c1p + c2p) / 2
        var hMean = h1p + h2p
        if !chromaProductIsZero {
            if abs(h1p - h2p) <= 180 { hMean /= 2 } else if hMean < 360 { hMean = (hMean + 360) / 2 } else { hMean = (hMean - 360) / 2 }
        }
        let t = 1 - 0.17 * cos((hMean - 30) * radians) + 0.24 * cos(2 * hMean * radians)
            + 0.32 * cos((3 * hMean + 6) * radians) - 0.20 * cos((4 * hMean - 63) * radians)
        let dTheta = 30 * exp(-pow((hMean - 275) / 25, 2.0))
        let rc = 2 * (pow(cMean, 7.0) / (pow(cMean, 7.0) + pow25to7)).squareRoot()
        let sl = 1 + 0.015 * pow(lMean - 50, 2.0) / (20 + pow(lMean - 50, 2.0)).squareRoot()
        let sc = 1 + 0.045 * cMean, sh = 1 + 0.015 * cMean * t
        let rt = -sin(2 * dTheta * radians) * rc
        let (l, c, h) = (dLp / sl, dCp / sc, dHp / sh)
        return (l * l + c * c + h * h + rt * c * h).squareRoot()
    }
}
