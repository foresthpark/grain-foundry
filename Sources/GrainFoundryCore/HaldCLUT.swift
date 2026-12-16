import Foundation

/// A Hald CLUT of level L: an L³×L³ image holding N=L² nodes per axis, red varying fastest.
/// Input and output are encoded sRGB (the RawTherapee collection's documented domain).
public struct HaldCLUT: Sendable {
    public let level: Int
    public let nodesPerAxis: Int
    public let bitDepth: Int
    public let isMonochrome: Bool
    let samples: [UInt16]
    let channels: Int
    let maxCode: Double

    public init(image: PNGImage) throws {
        guard image.width == image.height else { throw FoundryError.invalidHald("image is \(image.width)x\(image.height), not square") }
        guard let level = (2...16).first(where: { $0 * $0 * $0 == image.width }) else {
            throw FoundryError.invalidHald("width \(image.width) is not a Hald size (L³ for L in 2...16)")
        }
        self.level = level
        nodesPerAxis = level * level
        bitDepth = image.bitDepth
        // Grayscale storage, or RGB with identical channels at every node (toned looks stay colour).
        isMonochrome = image.channels == 1 || Self.hasEqualChannels(image.samples)
        samples = image.samples
        channels = image.channels
        maxCode = image.bitDepth == 8 ? 255 : 65535
    }

    /// An exact 16-bit identity table, for measuring the converter's own noise floor.
    public static func identity(level: Int) -> HaldCLUT {
        let n = level * level, side = level * level * level
        var samples = [UInt16](repeating: 0, count: side * side * 3)
        for pixel in 0..<n * n * n {
            let index = SIMD3(pixel % n, pixel / n % n, pixel / (n * n))
            for channel in 0..<3 { samples[3 * pixel + channel] = UInt16((Double(index[channel]) * 65535 / Double(n - 1)).rounded()) }
        }
        return try! HaldCLUT(image: PNGImage(width: side, height: side, channels: 3, bitDepth: 16, samples: samples))
    }

    static func hasEqualChannels(_ samples: [UInt16]) -> Bool {
        for pixel in stride(from: 0, to: samples.count, by: 3) where samples[pixel] != samples[pixel + 1] || samples[pixel] != samples[pixel + 2] {
            return false
        }
        return true
    }

    public init(contentsOf url: URL) throws {
        try self.init(image: PNGImage(contentsOf: url))
    }

    func node(_ r: Int, _ g: Int, _ b: Int) -> SIMD3<Double> {
        let pixel = (r + nodesPerAxis * (g + nodesPerAxis * b)) * channels
        if channels == 1 {
            return SIMD3(repeating: Double(samples[pixel]) / maxCode)
        }
        return SIMD3(Double(samples[pixel]), Double(samples[pixel + 1]), Double(samples[pixel + 2])) / maxCode
    }

    /// Tetrahedral interpolation of encoded sRGB in 0...1.
    public func apply(_ rgb: SIMD3<Double>) -> SIMD3<Double> {
        tetrahedral(rgb.clamped(lowerBound: .zero, upperBound: .one) * Double(nodesPerAxis - 1), gridPoints: nodesPerAxis, node: node)
    }
}
