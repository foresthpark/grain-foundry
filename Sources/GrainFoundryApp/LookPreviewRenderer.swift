@preconcurrency import CoreGraphics
import CryptoKit
import Foundation
import GrainFoundryCore
import ImageIO

/// Renders previews of each look: the preview image graded through the Hald CLUT, as Capture One would after rendering.
/// Grades a few looks at once (each decoded Hald is ~18 MB) and keeps frame previews on disk, so a relaunch shows them at once.
actor LookPreviewRenderer {
    private static let parallelGrades = 4
    private static let diskCache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "GrainFoundry/Previews")

    /// Contact-sheet frames and the compare view, both 3:2.
    enum Size: Int {
        case frame = 360, compare = 1440
        var width: Int { rawValue }
        var height: Int { rawValue * 2 / 3 }
    }

    /// Identifies the preview image in disk-cache keys: the photo and its modification date, or the chart's version.
    private var sourceKey = "chart-1"
    private var runningGrades = 0
    private var waitingGrades: [CheckedContinuation<Void, Never>] = []
    private var sources: [Size: [UInt8]] = [:]
    private var frameCache: [URL: CGImage] = [:]

    /// Switches the preview image (nil: the built-in test chart) and returns it ungraded at each size.
    func usePreview(photo: URL?) throws -> [Size: CGImage] {
        var images: [Size: CGImage] = [:], pixels: [Size: [UInt8]] = [:]
        for size in [Size.frame, .compare] {
            let context = Self.makeContext(size)
            if let photo { try Self.drawPhoto(photo, in: context, size: size) } else { Self.drawTestChart(in: context, size: size) }
            images[size] = context.makeImage()!
            pixels[size] = Array(UnsafeRawBufferPointer(start: context.data, count: context.bytesPerRow * context.height))
        }
        let modified = photo.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        sourceKey = photo.map { "\($0.path)|\(modified?.timeIntervalSince1970 ?? 0)" } ?? "chart-1"
        sources = pixels
        frameCache = [:]
        return images
    }

    func preview(of look: URL, size: Size = .frame) async throws -> CGImage? {
        if size == .frame, let cached = frameCache[look] { return cached }
        guard let pixels = sources[size] else { return nil }
        let cacheFile = size == .frame ? cacheURL(for: look) : nil
        if let cacheFile, let image = Self.readPNG(cacheFile) {
            frameCache[look] = image
            return image
        }
        await startGrade()
        defer { finishGrade() }
        guard !Task.isCancelled else { return nil }
        let key = sourceKey
        let image = try await Self.grade(pixels, through: look, size: size)
        guard key == sourceKey else { return nil }  // the preview image changed while this one was grading
        if let cacheFile, let image {
            frameCache[look] = image
            Self.writePNG(image, to: cacheFile)
        }
        return image
    }

    private func startGrade() async {
        if runningGrades < Self.parallelGrades {
            runningGrades += 1
            return
        }
        await withCheckedContinuation { waitingGrades.append($0) }
    }

    /// Hands the slot straight to the next waiting grade, if any.
    private func finishGrade() {
        if waitingGrades.isEmpty { runningGrades -= 1 } else { waitingGrades.removeFirst().resume() }
    }

    private func cacheURL(for look: URL) -> URL {
        let modified = (try? look.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        let digest = SHA256.hash(data: Data("\(look.path)|\(modified)|\(sourceKey)|\(Size.frame.width)".utf8))
        return Self.diskCache.appending(path: digest.map { String(format: "%02x", $0) }.joined() + ".png")
    }

    /// Runs off the actor so several looks grade in parallel.
    private static func grade(_ source: [UInt8], through look: URL, size: Size) async throws -> CGImage? {
        var pixels = source
        let hald = try HaldCLUT(contentsOf: look)
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let rgb = SIMD3<Double>(Double(pixels[offset]), Double(pixels[offset + 1]), Double(pixels[offset + 2])) / 255
            let out: SIMD3<Double> = (hald.apply(rgb) * 255.0).rounded(.toNearestOrAwayFromZero)
            (pixels[offset], pixels[offset + 1], pixels[offset + 2]) = (UInt8(out.x), UInt8(out.y), UInt8(out.z))
        }
        return image(from: pixels, size: size)
    }

    private static func readPNG(_ url: URL) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    private static func writePNG(_ image: CGImage, to url: URL) {
        try? FileManager.default.createDirectory(at: diskCache, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    enum PreviewError: LocalizedError {
        case unreadablePhoto
        var errorDescription: String? { "That file isn't an image Grain Foundry can read. Choose a JPEG, HEIC, PNG or TIFF." }
    }

    // MARK: - Bitmaps

    private static func makeContext(_ size: Size) -> CGContext {
        CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: size.width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    }

    private static func image(from bytes: [UInt8], size: Size) -> CGImage? {
        CGImage(width: size.width, height: size.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func drawPhoto(_ photo: URL, in context: CGContext, size: Size) throws {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: size.width] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(photo as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { throw PreviewError.unreadablePhoto }
        let scale = max(Double(size.width) / Double(image.width), Double(size.height) / Double(image.height))
        let drawn = CGSize(width: Double(image.width) * scale, height: Double(image.height) * scale)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (Double(size.width) - drawn.width) / 2, y: (Double(size.height) - drawn.height) / 2,
                                       width: drawn.width, height: drawn.height))
    }

    /// The 24 ColorChecker Classic patches (published sRGB values): skin, sky, foliage, primaries and a gray ramp,
    /// the colors film looks are judged on.
    private static let checker: [[(Int, Int, Int)]] = [
        [(115, 82, 68), (194, 150, 130), (98, 122, 157), (87, 108, 67), (133, 128, 177), (103, 189, 170)],
        [(214, 126, 44), (80, 91, 166), (193, 90, 99), (94, 60, 108), (157, 188, 64), (224, 163, 46)],
        [(56, 61, 150), (70, 148, 73), (175, 54, 60), (231, 199, 31), (187, 86, 149), (8, 133, 161)],
        [(243, 243, 242), (200, 200, 200), (160, 160, 160), (122, 122, 121), (85, 85, 85), (52, 52, 52)],
    ]

    private static func drawTestChart(in context: CGContext, size: Size) {
        let width = Double(size.width), height = Double(size.height)
        context.setFillColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let gap = width / 55, columns = 6.0, rows = 4.0
        let patch = CGSize(width: (width - gap * (columns + 1)) / columns, height: (height - gap * (rows + 1)) / rows)
        for (row, colors) in checker.enumerated() {
            for (column, color) in colors.enumerated() {
                context.setFillColor(red: Double(color.0) / 255, green: Double(color.1) / 255, blue: Double(color.2) / 255, alpha: 1)
                let y = height - Double(row + 1) * (patch.height + gap)
                context.fill(CGRect(x: gap + Double(column) * (patch.width + gap), y: y, width: patch.width, height: patch.height))
            }
        }
    }
}
