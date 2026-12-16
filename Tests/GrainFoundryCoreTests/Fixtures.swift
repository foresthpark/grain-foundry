import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import GrainFoundryCore

/// Local fixtures are gitignored (proprietary ICCs, CC BY-SA LUTs); tests needing them are skipped when absent.
enum Fixtures {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let baseICC = root.appending(path: "base-icc-profiles/FujiX100VI-Base.icm")
    static let haldFolder = root.appending(path: "HaldCLUT")
    static let c1Inputs = URL(filePath: "/Applications/Capture One.app/Contents/Frameworks/ImageProcessing.framework/Versions/A/Resources/Profiles/Input")

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
    static func hald(_ relativePath: String) -> URL { haldFolder.appending(path: relativePath) }

    /// Builds a Hald CLUT in memory whose node (r,g,b) holds `transform(r,g,b)` in 0...1.
    static func makeHald(level: Int, bitDepth: Int, _ transform: (SIMD3<Double>) -> SIMD3<Double>) -> HaldCLUT {
        let n = level * level, maxCode = bitDepth == 8 ? 255.0 : 65535.0
        var samples = [UInt16](repeating: 0, count: n * n * n * 3)
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    let value = transform(SIMD3(Double(r), Double(g), Double(b)) / Double(n - 1))
                    let pixel = 3 * (r + n * g + n * n * b)
                    for c in 0..<3 { samples[pixel + c] = UInt16((value[c] * maxCode).rounded()) }
                }
            }
        }
        let side = level * level * level
        return try! HaldCLUT(image: PNGImage(width: side, height: side, channels: 3, bitDepth: bitDepth, samples: samples))
    }

    /// Raw samples as ImageIO decodes them, used as an independent oracle (no colour matching is applied to provider bytes).
    static func imageIOSamples(_ url: URL) throws -> PNGImage {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let data = try #require(image.dataProvider?.data) as Data
        let bytesPerSample = image.bitsPerComponent / 8
        let samplesPerPixel = image.bitsPerPixel / image.bitsPerComponent
        let channels = image.colorSpace?.numberOfComponents ?? 3
        let littleEndian = image.bitmapInfo.contains(CGBitmapInfo.byteOrder16Little)
        var samples = [UInt16]()
        samples.reserveCapacity(image.width * image.height * channels)
        data.withUnsafeBytes { raw in
            for y in 0..<image.height {
                for x in 0..<image.width {
                    for c in 0..<channels {
                        let at = y * image.bytesPerRow + (x * samplesPerPixel + c) * bytesPerSample
                        if bytesPerSample == 1 {
                            samples.append(UInt16(raw[at]))
                        } else {
                            let (hi, lo) = littleEndian ? (raw[at + 1], raw[at]) : (raw[at], raw[at + 1])
                            samples.append(UInt16(hi) << 8 | UInt16(lo))
                        }
                    }
                }
            }
        }
        return PNGImage(width: image.width, height: image.height, channels: channels, bitDepth: image.bitsPerComponent, samples: samples)
    }
}

func writeBE16(_ bytes: inout [UInt8], _ offset: Int, _ value: UInt16) {
    bytes[offset] = UInt8(value >> 8)
    bytes[offset + 1] = UInt8(value & 0xFF)
}
