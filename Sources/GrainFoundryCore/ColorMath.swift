import simd

/// PCS and sRGB conversions. Matrices use column vectors: `rgb = xyzToLinearSRGB * xyz`.
public enum ColorMath {
    public static let d50 = SIMD3<Double>(0.9642, 1.0, 0.8249)
    static let d65 = SIMD3<Double>(0.95047, 1.0, 1.08883)

    static let srgbToXYZD65 = simd_double3x3(rows: [
        SIMD3(0.4124564, 0.3575761, 0.1804375),
        SIMD3(0.2126729, 0.7151522, 0.0721750),
        SIMD3(0.0193339, 0.1191920, 0.9503041),
    ])

    static let bradford = simd_double3x3(rows: [
        SIMD3(0.8951, 0.2664, -0.1614),
        SIMD3(-0.7502, 1.7135, 0.0367),
        SIMD3(0.0389, -0.0685, 1.0296),
    ])

    static let d65ToD50: simd_double3x3 = {
        let gain = (bradford * d50) / (bradford * d65)
        return bradford.inverse * simd_double3x3(diagonal: gain) * bradford
    }()

    public static let linearSRGBToXYZ = d65ToD50 * srgbToXYZD65
    public static let xyzToLinearSRGB = linearSRGBToXYZ.inverse

    static let delta = 6.0 / 29.0

    public static func labToXYZ(_ lab: SIMD3<Double>) -> SIMD3<Double> {
        let fy = (lab.x + 16) / 116
        let f = SIMD3(fy + lab.y / 500, fy, fy - lab.z / 200)
        func inverse(_ t: Double) -> Double { t > delta ? t * t * t : 3 * delta * delta * (t - 4.0 / 29.0) }
        return SIMD3(inverse(f.x), inverse(f.y), inverse(f.z)) * d50
    }

    public static func xyzToLab(_ xyz: SIMD3<Double>) -> SIMD3<Double> {
        let t = xyz / d50
        func forward(_ t: Double) -> Double { t > delta * delta * delta ? cbrt(t) : t / (3 * delta * delta) + 4.0 / 29.0 }
        let f = SIMD3(forward(t.x), forward(t.y), forward(t.z))
        return SIMD3(116 * f.y - 16, 500 * (f.x - f.y), 200 * (f.y - f.z))
    }

    public static func srgbEncode(_ x: Double) -> Double {
        x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
    }

    public static func srgbDecode(_ y: Double) -> Double {
        y <= 0.04045 ? y / 12.92 : pow((y + 0.055) / 1.055, 2.4)
    }

    // ICC v2 16-bit Lab (lut16Type): L 0...100 -> 0...65280, a/b -128...127.996 -> 0...65280.
    static let maxV2LabCode = 65280.0

    /// Takes codes as Double so interpolated (non-integer) codes decode too.
    public static func decodeV2Lab(_ code: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(code.x / 652.8, code.y / 256 - 128, code.z / 256 - 128)
    }

    /// Returns the encoded code and how many channels had to be clamped into range.
    public static func encodeV2Lab(_ lab: SIMD3<Double>) -> (code: SIMD3<UInt16>, clampedChannels: Int) {
        let raw = SIMD3(lab.x * 652.8, (lab.y + 128) * 256, (lab.z + 128) * 256)
        let rounded = raw.rounded(.toNearestOrEven)
        let clamped = rounded.clamped(lowerBound: .zero, upperBound: SIMD3(repeating: maxV2LabCode))
        let changed = (0..<3).filter { clamped[$0] != rounded[$0] }.count
        return (SIMD3<UInt16>(clamped), changed)
    }
}
