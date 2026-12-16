import Foundation

/// A Capture One-style camera input profile: ICC v2, `scnr`, RGB -> Lab, with `mft2` A2Bx transforms.
/// Parsing validates the whole supported subset up front, so composition never meets surprises.
public struct ICCProfile: Sendable {
    public struct Tag: Sendable {
        public let signature: String
        public let offset: Int
        public let length: Int
    }

    /// Location of one lut16Type CLUT inside the file.
    public struct LUT16: Sendable {
        public let tag: String
        let tagOffset: Int
        public let gridPoints: Int
        public let inputEntries: Int
        public let outputEntries: Int
        let clutOffset: Int
        var nodeCount: Int { gridPoints * gridPoints * gridPoints }
        var outputTablesOffset: Int { clutOffset + 6 * nodeCount }
    }

    public let bytes: [UInt8]
    public let tags: [Tag]
    public let transforms: [LUT16]

    public static let maxSize = 32 << 20

    public init(contentsOf url: URL) throws {
        try self.init(bytes: [UInt8](Data(contentsOf: url)))
    }

    public init(bytes: [UInt8]) throws {
        guard bytes.count >= 132, bytes.count <= Self.maxSize else { throw FoundryError.invalidICC("size \(bytes.count) bytes") }
        guard Int(readBE32(bytes, 0)) == bytes.count else { throw FoundryError.invalidICC("declared size does not match file") }
        guard Self.signature(bytes, 36) == "acsp" else { throw FoundryError.invalidICC("missing acsp signature") }
        guard bytes[8] == 2 else { throw FoundryError.unsupportedICC("ICC version \(bytes[8]) (only v2)") }
        let header = (Self.signature(bytes, 12), Self.signature(bytes, 16), Self.signature(bytes, 20))
        guard header == ("scnr", "RGB ", "Lab ") else {
            throw FoundryError.unsupportedICC("class/space/PCS \(header) (need scnr/RGB/Lab)")
        }

        let count = Int(readBE32(bytes, 128))
        let tableEnd = 132 + 12 * count
        guard count <= 200, tableEnd <= bytes.count else { throw FoundryError.invalidICC("tag table of \(count) entries") }
        tags = try (0..<count).map { index in
            let entry = 132 + 12 * index
            let tag = Tag(signature: Self.signature(bytes, entry), offset: Int(readBE32(bytes, entry + 4)), length: Int(readBE32(bytes, entry + 8)))
            guard tag.offset >= tableEnd, tag.length >= 8, tag.offset <= bytes.count - tag.length else {
                throw FoundryError.invalidICC("tag \(tag.signature.debugDescription) is out of bounds")
            }
            return tag
        }

        // Payloads may be shared exactly (A2B1/A2B2 aliasing A2B0) but must not partially overlap.
        let ranges = Set(tags.map { $0.offset..<$0.offset + $0.length }).sorted { $0.lowerBound < $1.lowerBound }
        for (a, b) in zip(ranges, ranges.dropFirst()) where b.lowerBound < a.upperBound {
            throw FoundryError.invalidICC("tag payloads partially overlap at byte \(b.lowerBound)")
        }

        // A2B1/A2B2 may share A2B0's payload; parse each distinct payload once.
        var seenOffsets = Set<Int>()
        transforms = try tags.filter { $0.signature.hasPrefix("A2B") && seenOffsets.insert($0.offset).inserted }.map {
            try Self.parseLUT16($0, bytes)
        }
        guard transforms.contains(where: { $0.tag == "A2B0" }) else { throw FoundryError.unsupportedICC("no A2B0 transform") }
        self.bytes = bytes
    }

    static func parseLUT16(_ tag: Tag, _ bytes: [UInt8]) throws -> LUT16 {
        let o = tag.offset
        guard signature(bytes, o) == "mft2" else { throw FoundryError.unsupportedICC("\(tag.signature) is \(signature(bytes, o)), only mft2") }
        guard tag.length >= 52, bytes[o + 8] == 3, bytes[o + 9] == 3 else { throw FoundryError.unsupportedICC("\(tag.signature) is not 3-in/3-out") }
        let grid = Int(bytes[o + 10])
        let identity: [UInt32] = [65536, 0, 0, 0, 65536, 0, 0, 0, 65536]
        guard (0..<9).map({ readBE32(bytes, o + 12 + 4 * $0) }) == identity else {
            throw FoundryError.unsupportedICC("\(tag.signature) has a non-identity matrix")
        }
        let inputEntries = Int(readBE16(bytes, o + 48)), outputEntries = Int(readBE16(bytes, o + 50))
        guard grid >= 2, (2...4096).contains(inputEntries), (2...4096).contains(outputEntries) else {
            throw FoundryError.invalidICC("\(tag.signature) grid \(grid), curves \(inputEntries)/\(outputEntries)")
        }
        let clutOffset = o + 52 + 6 * inputEntries
        let outputOffset = clutOffset + 6 * grid * grid * grid
        guard outputOffset + 6 * outputEntries <= o + tag.length else { throw FoundryError.invalidICC("\(tag.signature) is truncated") }

        // The CLUT holds Lab directly only when the output curves are identity.
        for channel in 0..<3 {
            for entry in 0..<outputEntries {
                let expected = (Double(entry) * 65535 / Double(outputEntries - 1)).rounded()
                guard Double(readBE16(bytes, outputOffset + 2 * (channel * outputEntries + entry))) == expected else {
                    throw FoundryError.unsupportedICC("\(tag.signature) has non-identity output curves")
                }
            }
        }
        return LUT16(tag: tag.signature, tagOffset: o, gridPoints: grid, inputEntries: inputEntries, outputEntries: outputEntries, clutOffset: clutOffset)
    }

    static func signature(_ bytes: [UInt8], _ offset: Int) -> String {
        String(decoding: bytes[offset..<offset + 4], as: UTF8.self)
    }

    public var description: String? {
        guard let tag = tags.first(where: { $0.signature == "desc" }), tag.length >= 12, Self.signature(bytes, tag.offset) == "desc" else {
            return nil
        }
        let length = Int(readBE32(bytes, tag.offset + 8))
        guard length > 0, length <= tag.length - 12 else { return nil }
        return String(decoding: bytes[tag.offset + 12..<tag.offset + 12 + length - 1], as: UTF8.self)
    }

    public var copyright: String? {
        guard let tag = tags.first(where: { $0.signature == "cprt" }), Self.signature(bytes, tag.offset) == "text" else { return nil }
        return String(decoding: bytes[tag.offset + 8..<tag.offset + tag.length], as: UTF8.self)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
    }
}
