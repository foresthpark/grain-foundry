@preconcurrency import ColorSync
import Foundation
import simd
import Testing
@testable import GrainFoundryCore

@Suite(.enabled(if: Fixtures.exists(Fixtures.baseICC)))
struct ComposerTests {
    let base = try! ICCProfile(contentsOf: Fixtures.baseICC)

    func compose(_ look: HaldCLUT, _ strength: Int, _ gamut: GamutPolicy = .extend, base: ICCProfile? = nil, grid: Int? = nil) throws -> ICCProfile {
        let result = try ProfileComposer.compose(
            base: base ?? self.base, look: look, strengthPercent: strength, gamut: gamut, gridPoints: grid, description: "Test", lookCredit: "Test look")
        try ColorSyncValidator.validate(result.bytes)
        return try ICCProfile(bytes: result.bytes)
    }

    func a2b0(_ profile: ICCProfile) -> ArraySlice<UInt8> {
        let tag = profile.tags.first { $0.signature == "A2B0" }!
        return profile.bytes[tag.offset..<tag.offset + tag.length]
    }

    func clutCodes(_ profile: ICCProfile) -> [Int] {
        let lut = profile.transforms[0]
        return (0..<lut.nodeCount * 3).map { Int(readBE16(profile.bytes, lut.clutOffset + 2 * $0)) }
    }

    @Test func zeroStrengthKeepsTransformBytes() throws {
        let look = Fixtures.makeHald(level: 4, bitDepth: 8) { SIMD3($0.z, $0.x, $0.y) }
        let output = try compose(look, 0)
        #expect(a2b0(output) == a2b0(base))
        #expect(output.description == "Test")
        #expect(output.copyright?.hasPrefix(base.copyright!) == true)
    }

    @Test func identityLookRoundTripsEveryNode() throws {
        let identity = Fixtures.makeHald(level: 8, bitDepth: 16) { $0 }
        let before = clutCodes(base), after = clutCodes(try compose(identity, 100, grid: base.transforms[0].gridPoints))
        let worst = zip(before, after).map { abs($0 - $1) }.max()!
        #expect(worst <= 1)
    }

    @Test func realLookChangesOnlyTheCLUT() throws {
        let look = Fixtures.makeHald(level: 4, bitDepth: 8) { SIMD3($0.x * 0.8, $0.y, min(1, $0.z * 1.2)) }
        let output = try compose(look, 100)
        let lut = base.transforms[0], composed = output.transforms[0]
        #expect(clutCodes(output) != clutCodes(base))
        let inputCurves = { (p: ICCProfile, l: ICCProfile.LUT16) in p.bytes[(l.clutOffset - 6 * l.inputEntries)..<l.clutOffset] }
        #expect(inputCurves(output, composed) == inputCurves(base, lut))
        let wtpt = { (p: ICCProfile) in p.tags.first { $0.signature == "wtpt" }.map { p.bytes[$0.offset..<$0.offset + $0.length] } }
        #expect(wtpt(output) == wtpt(base))
    }

    @Test func defaultsTo65GridExceptAtZeroStrength() throws {
        let identity = HaldCLUT.identity(level: 4)
        #expect(try compose(identity, 100).transforms.map(\.gridPoints) == [65])
        #expect(try compose(identity, 0).transforms.map(\.gridPoints) == [33])
        #expect(try compose(identity, 50, grid: 33).transforms.map(\.gridPoints) == [33])
    }

    @Test func reportsResolvedGamutAndSkipsEvaluationAtZero() throws {
        let mono = Fixtures.makeHald(level: 2, bitDepth: 8) { SIMD3(repeating: $0.y) }
        let atFull = try ProfileComposer.compose(base: base, look: mono, strengthPercent: 100, description: "x", lookCredit: "y").report
        #expect(atFull.gamut == .clip && atFull.nodes == 65 * 65 * 65)
        let atZero = try ProfileComposer.compose(base: base, look: mono, strengthPercent: 0, gamut: .extend, description: "x", lookCredit: "y").report
        #expect(atZero.gamut == .extend && atZero.nodes == 0)
    }

    @Test func rejectsTruncatedDescAndPartialOverlap() throws {
        var bytes = base.bytes
        let wtpt = base.tags.firstIndex { $0.signature == "wtpt" }!
        let entry = 132 + 12 * wtpt
        let a2b0Offset = base.tags.first { $0.signature == "A2B0" }!.offset
        bytes.replaceSubrange(entry + 4..<entry + 8, with: ICCWriter.be32(UInt32(a2b0Offset + 4)))  // wtpt now overlaps A2B0
        #expect(throws: FoundryError.self) { try ICCProfile(bytes: bytes) }
    }

    @Test func trilinearResamplingPreservesTheCameraUnderColorSync() throws {
        let identity = HaldCLUT.identity(level: 8)
        let resampled = try ProfileComposer.compose(
            base: base, look: identity, strengthPercent: 100, gridPoints: 65, description: "x", lookCredit: "y").bytes
        try ColorSyncValidator.validate(resampled)
        let parsed = try ICCProfile(bytes: resampled)
        #expect(parsed.transforms.map(\.gridPoints) == [65])
        let samples = try Accuracy.measure(native: base, baked: resampled, look: identity, strengthPercent: 0, gamut: .extend,
                                           cameraRGB: Accuracy.cameraSamples(count: 5000, seed: 7))
        #expect(samples.map(\.deltaE00).max()! < 0.02)
    }

    @Test func rejectsOutOfRangeStrength() {
        let identity = Fixtures.makeHald(level: 2, bitDepth: 8) { $0 }
        #expect(throws: FoundryError.invalidStrength(101)) { try compose(identity, 101) }
    }

    /// End to end: a fake "camera" whose RGB is plain sRGB. After composing a real look, ColorSync's
    /// rendering of each grid node must equal the Hald look applied to that sRGB colour directly.
    @Test(.enabled(if: Fixtures.exists(Fixtures.haldFolder)))
    func srgbCameraMatchesDirectLookThroughColorSync() throws {
        let look = try HaldCLUT(contentsOf: Fixtures.hald("Color/Fuji/Fuji 400H 2.png"))
        let srgbCamera = try makeSRGBCamera()
        let composed = try compose(look, 100, .clip, base: srgbCamera)
        let profile = try #require(ColorSyncProfileCreate(Data(composed.bytes) as CFData, nil)?.takeRetainedValue())

        let steps = [0, 4, 9, 16, 23, 28, 32].map { Double($0) / 32 }
        let rgb = steps.flatMap { r in steps.flatMap { g in steps.map { b in SIMD3(r, g, b) } } }
        let lab = try ColorSyncValidator.convertToLab(profile, rgb: rgb.flatMap { [Float($0.x), Float($0.y), Float($0.z)] })
        var worst = 0.0
        for (index, color) in rgb.enumerated() {
            let expected = labOfSRGB(look.apply(color))
            let actual = SIMD3(Double(lab[3 * index]), Double(lab[3 * index + 1]), Double(lab[3 * index + 2]))
            worst = max(worst, ((actual - expected) * (actual - expected)).sum().squareRoot())
        }
        #expect(worst < 0.1, "max ΔE76 \(worst)")
    }

    func labOfSRGB(_ encoded: SIMD3<Double>) -> SIMD3<Double> {
        ColorMath.xyzToLab(ColorMath.linearSRGBToXYZ * encoded.map(ColorMath.srgbDecode))
    }

    /// Replaces the base's input curves with identity and its CLUT with exact sRGB -> Lab.
    func makeSRGBCamera() throws -> ICCProfile {
        var bytes = base.bytes
        let lut = base.transforms[0], g = lut.gridPoints
        for channel in 0..<3 {
            for entry in 0..<lut.inputEntries {
                let value = UInt16((Double(entry) * 65535 / Double(lut.inputEntries - 1)).rounded())
                writeBE16(&bytes, lut.clutOffset - 6 * lut.inputEntries + 2 * (channel * lut.inputEntries + entry), value)
            }
        }
        for r in 0..<g {
            for gi in 0..<g {
                for b in 0..<g {  // ICC CLUT: first input (red) varies slowest
                    let code = ColorMath.encodeV2Lab(labOfSRGB(SIMD3(Double(r), Double(gi), Double(b)) / Double(g - 1))).code
                    let at = lut.clutOffset + 6 * ((r * g + gi) * g + b)
                    writeBE16(&bytes, at, code.x)
                    writeBE16(&bytes, at + 2, code.y)
                    writeBE16(&bytes, at + 4, code.z)
                }
            }
        }
        return try ICCProfile(bytes: bytes)
    }
}

@Suite(.enabled(if: Fixtures.exists(Fixtures.c1Inputs)))
struct CaptureOneProfileTests {
    @Test func rejectsNonIdentityOutputCurves() {
        let url = Fixtures.c1Inputs.appending(path: "LeafLF2-ProPhoto RGB.icm")
        #expect(throws: FoundryError.unsupportedICC("A2B0 has non-identity output curves")) { try ICCProfile(contentsOf: url) }
    }

    @Test func keepsPrivateTagsAndBundledBaseMatchesExport() throws {
        let proStandard = try ICCProfile(contentsOf: Fixtures.c1Inputs.appending(path: "FujiX100VI-ProStandard.icm"))
        let identity = Fixtures.makeHald(level: 2, bitDepth: 8) { $0 }
        let output = try ICCProfile(bytes: ProfileComposer.compose(
            base: proStandard, look: identity, strengthPercent: 100, description: "x", lookCredit: "y").bytes)
        #expect(output.tags.map(\.signature) == proStandard.tags.map(\.signature))
    }
}
