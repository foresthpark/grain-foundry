import Compression
import Foundation

/// Minimal lossless PNG reader for Hald CLUTs. Deliberately not ImageIO/NSImage:
/// LUT samples must never be color managed, premultiplied or resampled.
/// Supports non-interlaced 8/16-bit grayscale and RGB; colour metadata chunks are ignored.
public struct PNGImage: Sendable {
    public let width: Int
    public let height: Int
    public let channels: Int  // 1 = gray, 3 = RGB
    public let bitDepth: Int  // 8 or 16
    public let samples: [UInt16]  // row-major, interleaved, raw sample codes

    public static let maxSide = 4096

    public init(contentsOf url: URL) throws {
        try self.init(data: Data(contentsOf: url))
    }

    init(width: Int, height: Int, channels: Int, bitDepth: Int, samples: [UInt16]) {
        (self.width, self.height, self.channels, self.bitDepth, self.samples) = (width, height, channels, bitDepth, samples)
    }

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 8, bytes[0..<8].elementsEqual([137, 80, 78, 71, 13, 10, 26, 10]) else {
            throw FoundryError.invalidHald("not a PNG file")
        }
        var header: (width: Int, height: Int, depth: Int, colorType: Int)?
        var compressed = [UInt8]()
        var offset = 8
        chunks: while offset + 12 <= bytes.count {
            let length = Int(readBE32(bytes, offset))
            let type = String(decoding: bytes[offset + 4..<offset + 8], as: UTF8.self)
            let start = offset + 8
            guard length <= bytes.count - start - 4 else { throw FoundryError.invalidHald("truncated \(type) chunk") }
            switch type {
            case "IHDR":
                guard length == 13 else { throw FoundryError.invalidHald("bad IHDR") }
                guard bytes[start + 10] == 0, bytes[start + 11] == 0, bytes[start + 12] == 0 else {
                    throw FoundryError.unsupportedLUT("interlaced or nonstandard PNG")
                }
                header = (Int(readBE32(bytes, start)), Int(readBE32(bytes, start + 4)), Int(bytes[start + 8]), Int(bytes[start + 9]))
            case "IDAT":
                compressed.append(contentsOf: bytes[start..<start + length])
            case "IEND":
                break chunks
            default:
                break  // gAMA/iCCP/cHRM etc. are informational only for LUT data
            }
            offset = start + length + 4
        }
        guard let header else { throw FoundryError.invalidHald("missing IHDR") }
        let channels: Int
        switch header.colorType {
        case 0: channels = 1
        case 2: channels = 3
        default: throw FoundryError.unsupportedLUT("PNG colour type \(header.colorType) (only gray and RGB)")
        }
        guard header.depth == 8 || header.depth == 16 else { throw FoundryError.unsupportedLUT("PNG bit depth \(header.depth)") }
        guard (1...Self.maxSide).contains(header.width), (1...Self.maxSide).contains(header.height) else {
            throw FoundryError.unsupportedLUT("PNG dimensions \(header.width)x\(header.height) exceed \(Self.maxSide)")
        }

        let bytesPerPixel = channels * header.depth / 8
        let stride = header.width * bytesPerPixel
        let raw = try Self.inflateZlib(compressed, expectedSize: header.height * (stride + 1))
        let pixels = try Self.unfilter(raw, height: header.height, stride: stride, bytesPerPixel: bytesPerPixel)

        width = header.width
        height = header.height
        self.channels = channels
        bitDepth = header.depth
        samples = header.depth == 8
            ? pixels.map(UInt16.init)
            : (0..<pixels.count / 2).map { UInt16(pixels[2 * $0]) << 8 | UInt16(pixels[2 * $0 + 1]) }
    }

    static func inflateZlib(_ stream: [UInt8], expectedSize: Int) throws -> [UInt8] {
        // Apple's COMPRESSION_ZLIB is raw DEFLATE, so strip the 2-byte zlib header and verify Adler-32 ourselves.
        guard stream.count > 6, stream[0] & 0x0F == 8, (Int(stream[0]) << 8 | Int(stream[1])) % 31 == 0, stream[1] & 0x20 == 0 else {
            throw FoundryError.invalidHald("bad zlib header")
        }
        var output = [UInt8](repeating: 0, count: expectedSize + 1)
        let written = stream.withUnsafeBufferPointer { source in
            compression_decode_buffer(&output, output.count, source.baseAddress! + 2, source.count - 6, nil, COMPRESSION_ZLIB)
        }
        guard written == expectedSize else { throw FoundryError.invalidHald("image data is \(written) bytes, expected \(expectedSize)") }
        output.removeLast()
        guard adler32(output) == readBE32(stream, stream.count - 4) else { throw FoundryError.invalidHald("zlib checksum mismatch") }
        return output
    }

    static func adler32(_ data: [UInt8]) -> UInt32 {
        var a: UInt32 = 1, b: UInt32 = 0
        for chunkStart in stride(from: 0, to: data.count, by: 5552) {
            for byte in data[chunkStart..<min(chunkStart + 5552, data.count)] {
                a += UInt32(byte)
                b += a
            }
            a %= 65521
            b %= 65521
        }
        return b << 16 | a
    }

    static func unfilter(_ raw: [UInt8], height: Int, stride: Int, bytesPerPixel: Int) throws -> [UInt8] {
        var out = [UInt8](repeating: 0, count: height * stride)
        for y in 0..<height {
            let filter = raw[y * (stride + 1)]
            let source = y * (stride + 1) + 1
            let row = y * stride
            for x in 0..<stride {
                let left = x >= bytesPerPixel ? Int(out[row + x - bytesPerPixel]) : 0
                let up = y > 0 ? Int(out[row - stride + x]) : 0
                let upLeft = (y > 0 && x >= bytesPerPixel) ? Int(out[row - stride + x - bytesPerPixel]) : 0
                let predictor: Int
                switch filter {
                case 0: predictor = 0
                case 1: predictor = left
                case 2: predictor = up
                case 3: predictor = (left + up) / 2
                case 4: predictor = paeth(left, up, upLeft)
                default: throw FoundryError.invalidHald("bad PNG filter \(filter) on row \(y)")
                }
                out[row + x] = UInt8(truncatingIfNeeded: Int(raw[source + x]) + predictor)
            }
        }
        return out
    }

    static func paeth(_ a: Int, _ b: Int, _ c: Int) -> Int {
        let p = a + b - c
        let pa = abs(p - a), pb = abs(p - b), pc = abs(p - c)
        if pa <= pb && pa <= pc { return a }
        return pb <= pc ? b : c
    }
}

func readBE32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    UInt32(bytes[offset]) << 24 | UInt32(bytes[offset + 1]) << 16 | UInt32(bytes[offset + 2]) << 8 | UInt32(bytes[offset + 3])
}

func readBE16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
    UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1])
}
