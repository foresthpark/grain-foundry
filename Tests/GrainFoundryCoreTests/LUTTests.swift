import Foundation
import simd
import Testing
@testable import GrainFoundryCore

@Suite struct ColorMathTests {
    @Test func srgbWhiteMapsToD50() {
        let white = ColorMath.linearSRGBToXYZ * SIMD3<Double>(1, 1, 1)
        #expect(abs(white - ColorMath.d50).max() < 1e-4)
    }

    @Test func labRoundTrip() {
        for lab in [SIMD3<Double>(0, 0, 0), SIMD3(50, 20, -30), SIMD3(100, 0, 0), SIMD3(5, -60, 80), SIMD3(120, 90, -110)] {
            let back = ColorMath.xyzToLab(ColorMath.labToXYZ(lab))
            #expect(abs(back - lab).max() < 1e-10)
        }
    }

    @Test func srgbTransferRoundTripAndBreakpoint() {
        for x in stride(from: 0.0, through: 1.0, by: 0.001) {
            #expect(abs(ColorMath.srgbDecode(ColorMath.srgbEncode(x)) - x) < 1e-12)
        }
        #expect(abs(ColorMath.srgbEncode(0.0031308) - 0.04045) < 1e-5)
    }

    @Test func v2LabEncoding() {
        #expect(ColorMath.encodeV2Lab(SIMD3(100, 0, 0)).code == SIMD3(65280, 32768, 32768))
        #expect(ColorMath.encodeV2Lab(SIMD3(120, 0, 0)).clampedChannels == 1)
        #expect(ColorMath.encodeV2Lab(SIMD3(120, 200, -200)).clampedChannels == 3)
        #expect(ColorMath.decodeV2Lab(SIMD3<Double>(65280, 0, 65280)) == SIMD3(100, -128, 127))
    }
}

@Suite struct DeltaE2000Tests {
    // Reference pairs from Sharma, Wu & Dalal (2005), Table 1: L1 a1 b1 L2 a2 b2 ΔE00.
    // Plain arrays: SIMD3 test arguments trip a Swift 6.1 task-allocator alignment crash.
    @Test(arguments: [
        [50, 2.6772, -79.7751, 50, 0, -82.7485, 2.0425],
        [50, 0, 0, 50, -1, 2, 2.3669],
        [50, 2.5, 0, 73, 25, -18, 27.1492],
        [60.2574, -34.0099, 36.2677, 60.4626, -34.1751, 39.4387, 1.2644],
        [22.7233, 20.0904, -46.6940, 23.0331, 14.9730, -42.5619, 2.0373],
        [2.0776, 0.0795, -1.1350, 0.9033, -0.0636, -0.5514, 0.9082],
    ])
    func matchesReference(row: [Double]) {
        let lab1 = SIMD3(row[0], row[1], row[2]), lab2 = SIMD3(row[3], row[4], row[5])
        #expect(abs(Accuracy.deltaE2000(lab1, lab2) - row[6]) < 1e-4)
        #expect(abs(Accuracy.deltaE2000(lab2, lab1) - row[6]) < 1e-4)
    }
}

@Suite struct HaldTests {
    @Test(arguments: [8, 16])
    func identityHaldIsIdentity(bitDepth: Int) {
        let hald = Fixtures.makeHald(level: 4, bitDepth: bitDepth) { $0 }
        let tolerance = bitDepth == 8 ? 0.5 / 255 : 0.5 / 65535
        for rgb in [SIMD3<Double>(0, 0, 0), SIMD3(1, 1, 1), SIMD3(0.1, 0.52, 0.97), SIMD3(0.33, 0.33, 0.9), SIMD3(1, 0, 0.5)] {
            #expect(abs(hald.apply(rgb) - rgb).max() <= tolerance + 1e-12)
        }
    }

    @Test func interpolationIsTetrahedralNotTrilinear() {
        // Audit discriminator: output (rg, gb, br) on the first cell of a level-2 table at fractions (0.75, 0.5, 0.25).
        // Tetrahedral gives (0.5, 0.25, 0.25)/9; trilinear would give (0.375, 0.125, 0.1875)/9.
        let hald = Fixtures.makeHald(level: 2, bitDepth: 16) { SIMD3($0.x * $0.y, $0.y * $0.z, $0.z * $0.x) }
        let out = hald.apply(SIMD3(0.75, 0.5, 0.25) / 3)
        #expect(abs(out - SIMD3(0.5, 0.25, 0.25) / 9).max() < 1e-4)
    }

    @Test func asymmetricHaldKeepsAxes() {
        let hald = Fixtures.makeHald(level: 8, bitDepth: 16) { SIMD3($0.y, $0.z, $0.x * $0.x) }
        #expect(abs(hald.apply(SIMD3(0.5, 0.25, 0.75)) - SIMD3(0.25, 0.75, 0.25)).max() < 1e-3)
    }

    @Test func monochromeDetection() {
        #expect(Fixtures.makeHald(level: 2, bitDepth: 8) { SIMD3(repeating: $0.y) }.isMonochrome)
        #expect(!Fixtures.makeHald(level: 2, bitDepth: 8) { SIMD3($0.y, $0.y, $0.y * 0.9) }.isMonochrome)  // toned
    }

    @Test func builtInIdentity() {
        let rgb = SIMD3(0.3, 0.6, 0.9)
        #expect(abs(HaldCLUT.identity(level: 4).apply(rgb) - rgb).max() <= 0.5 / 65535 + 1e-12)
    }

    @Test(.enabled(if: Fixtures.exists(Fixtures.haldFolder)))
    func upstreamIdentityTIFFMatchesOurPixelOrder() throws {
        let image = try Fixtures.imageIOSamples(Fixtures.hald("Hald_CLUT_Identity_12.tif"))
        let hald = try HaldCLUT(image: image)
        #expect(hald.level == 12)
        for rgb in [SIMD3<Double>(0.2, 0.5, 0.8), SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(0.9, 0.1, 0.4)] {
            #expect(abs(hald.apply(rgb) - rgb).max() <= 1.0 / 255)
        }
    }

    @Test(.enabled(if: Fixtures.exists(Fixtures.haldFolder)), arguments: [
        "Color/Fuji/Fuji 400H 2.png",  // 8-bit RGB
        "Black-and-White/Ilford/Ilford Delta 100.png",  // 8-bit grayscale
        "Negative.png",  // 16-bit RGB
    ])
    func pngDecoderMatchesImageIO(path: String) throws {
        let ours = try PNGImage(contentsOf: Fixtures.hald(path))
        let oracle = try Fixtures.imageIOSamples(Fixtures.hald(path))
        #expect(ours.width == oracle.width && ours.channels == oracle.channels && ours.bitDepth == oracle.bitDepth)
        #expect(ours.samples == oracle.samples)
    }

    @Test func rejectsNonHaldSizes() {
        let image = PNGImage(width: 100, height: 100, channels: 3, bitDepth: 8, samples: [UInt16](repeating: 0, count: 30000))
        #expect(throws: FoundryError.self) { try HaldCLUT(image: image) }
    }
}
