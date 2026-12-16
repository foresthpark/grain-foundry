import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import GrainFoundryCore

@Suite struct ExportComparisonTests {
    let look = Fixtures.makeHald(level: 4, bitDepth: 16) { SIMD3($0.x * 0.7 + 0.1, $0.y, $0.z * $0.z) }

    /// Writes a 16-bit sRGB TIFF of `width`×`height` where each pixel is `color(x, y)`.
    func writeTIFF(_ color: (Int, Int) -> SIMD3<Double>, width: Int = 64, height: Int = 32) throws -> URL {
        var samples = [UInt16]()
        for y in 0..<height {
            for x in 0..<width {
                let c = color(x, y)
                samples += [c.x, c.y, c.z].map { UInt16(($0 * 65535).rounded()).bigEndian }
            }
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "gf-\(UUID().uuidString).tif")
        let image = try #require(CGImage(
            width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 48, bytesPerRow: width * 6,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder16Big.rawValue),
            provider: CGDataProvider(data: samples.withUnsafeBytes { Data($0) } as CFData)!, decode: nil, shouldInterpolate: false,
            intent: .defaultIntent))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.tiff" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    func gradient(_ x: Int, _ y: Int) -> SIMD3<Double> { SIMD3(Double(x) / 63, Double(y) / 31, Double((x + y) % 64) / 63) }

    @Test func readsSixteenBitSamplesExactly() throws {
        let image = try ExportComparison.readImage(try writeTIFF(gradient))
        #expect(image.width == 64 && image.height == 32)
        #expect(abs(Double(image.pixels[3 * (5 * 64 + 40)]) - 40.0 / 63) < 1e-4)
        #expect(abs(Double(image.pixels[3 * (5 * 64 + 40) + 1]) - 5.0 / 31) < 1e-4)
    }

    @Test func bakedMatchingTheLookScoresZero() throws {
        let native = try ExportComparison.readImage(try writeTIFF(gradient))
        let baked = try ExportComparison.readImage(try writeTIFF { look.apply(gradient($0, $1)) })
        #expect(try ExportComparison.compare(native: native, baked: baked, look: look).all.max < 0.01)
        #expect(try ExportComparison.compare(native: native, baked: native, look: look).all.mean > 1)
    }
}
