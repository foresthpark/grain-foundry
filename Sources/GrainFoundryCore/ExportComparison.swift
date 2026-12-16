import CoreGraphics
import Foundation
import ImageIO
import simd

/// Compares Capture One exports: the Hald applied to the native-profile export (the reference)
/// vs the export rendered through the baked profile. Both must be sRGB, same size, same settings.
public enum ExportComparison {
    public struct RGBImage: Sendable {
        public let width: Int, height: Int
        /// Interleaved encoded RGB, 0...1.
        public let pixels: [Float]
        public let colorSpaceName: String
    }

    public struct Result: Sendable {
        public let all: Accuracy.Stats
        public let shadows: Accuracy.Stats  // reference L* < 25
        public let midtones: Accuracy.Stats
        public let highlights: Accuracy.Stats  // reference L* > 75
        /// Per-pixel ΔE00, row-major.
        public let deltaE: [Float]
        public let width: Int, height: Int
    }

    /// Reads 8/16-bit RGB(A) samples as stored; the embedded profile is reported, not applied.
    public static func readImage(_ url: URL) throws -> RGBImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let data = image.dataProvider?.data as Data? else { throw FoundryError.invalidHald("cannot read \(url.lastPathComponent)") }
        let bytesPerSample = image.bitsPerComponent / 8
        let samplesPerPixel = image.bitsPerPixel / image.bitsPerComponent
        let alphaFirst = [.first, .premultipliedFirst, .noneSkipFirst].contains(image.alphaInfo)
        guard [1, 2].contains(bytesPerSample), samplesPerPixel >= 3, image.colorSpace?.numberOfComponents == 3,
              image.bitmapInfo.intersection(.floatComponents).isEmpty else {
            throw FoundryError.unsupportedLUT("\(url.lastPathComponent): need 8/16-bit integer RGB")
        }
        let littleEndian = image.bitmapInfo.contains(CGBitmapInfo.byteOrder16Little)
        let firstColor = alphaFirst ? 1 : 0, maxValue: Float = bytesPerSample == 1 ? 255 : 65535
        var pixels = [Float](repeating: 0, count: image.width * image.height * 3)
        let (width, height, bytesPerRow) = (image.width, image.height, image.bytesPerRow)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            func sample(_ at: Int) -> UInt16 {
                if bytesPerSample == 1 { return UInt16(raw[at]) }
                let (high, low) = littleEndian ? (raw[at + 1], raw[at]) : (raw[at], raw[at + 1])
                return UInt16(high) << 8 | UInt16(low)
            }
            for y in 0..<height {
                for x in 0..<width {
                    let pixelStart = y * bytesPerRow + (x * samplesPerPixel + firstColor) * bytesPerSample
                    for c in 0..<3 {
                        pixels[3 * (y * width + x) + c] = Float(sample(pixelStart + c * bytesPerSample)) / maxValue
                    }
                }
            }
        }
        let name = (image.colorSpace?.name as String?) ?? image.colorSpace.flatMap { $0.copyICCData() }.map { _ in "embedded ICC" } ?? "unknown"
        return RGBImage(width: image.width, height: image.height, pixels: pixels, colorSpaceName: name)
    }

    public static func compare(native: RGBImage, baked: RGBImage, look: HaldCLUT, strengthPercent: Int = 100) throws -> Result {
        guard native.width == baked.width, native.height == baked.height else {
            throw FoundryError.validationFailed("sizes differ: \(native.width)x\(native.height) vs \(baked.width)x\(baked.height)")
        }
        let strength = Double(strengthPercent) / 100
        let count = native.width * native.height
        var deltaE = [Float](repeating: 0, count: count)
        var bands: [[Double]] = [[], [], []]
        for i in 0..<count {
            let encoded = SIMD3(Double(native.pixels[3 * i]), Double(native.pixels[3 * i + 1]), Double(native.pixels[3 * i + 2]))
            let expected = encoded + strength * (look.apply(encoded) - encoded)
            let actual = SIMD3(Double(baked.pixels[3 * i]), Double(baked.pixels[3 * i + 1]), Double(baked.pixels[3 * i + 2]))
            let expectedLab = labOfSRGB(expected)
            let difference = Accuracy.deltaE2000(expectedLab, labOfSRGB(actual))
            deltaE[i] = Float(difference)
            bands[expectedLab.x < 25 ? 0 : expectedLab.x > 75 ? 2 : 1].append(difference)
        }
        return Result(
            all: Accuracy.Stats(deltaE.map(Double.init)), shadows: Accuracy.Stats(bands[0]), midtones: Accuracy.Stats(bands[1]),
            highlights: Accuracy.Stats(bands[2]), deltaE: deltaE, width: native.width, height: native.height)
    }

    static func labOfSRGB(_ encoded: SIMD3<Double>) -> SIMD3<Double> {
        ColorMath.xyzToLab(ColorMath.linearSRGBToXYZ * encoded.map(ColorMath.srgbDecode))
    }

    /// Grayscale PNG: black = 0, white = `fullScale` ΔE00 or more.
    public static func writeHeatmap(_ result: Result, to url: URL, fullScale: Float = 10) throws {
        let gray = result.deltaE.map { UInt8(min(255, ($0 / fullScale * 255).rounded())) }
        guard let provider = CGDataProvider(data: Data(gray) as CFData),
              let image = CGImage(width: result.width, height: result.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: result.width,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider,
                                  decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw FoundryError.validationFailed("cannot write heatmap")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FoundryError.validationFailed("cannot write heatmap") }
    }
}
