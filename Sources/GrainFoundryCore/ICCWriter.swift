import Foundation

/// Rebuilds an ICC v2 file with a fresh tag table. Payloads are copied verbatim unless `payloads` replaces them
/// (keyed by original offset, so every tag sharing that payload gets the replacement and stays shared).
/// `desc` and `cprt` are replaced, and `desc` is added if missing (some bundled profiles have a corrupted desc signature, kept as-is).
enum ICCWriter {
    static func rebuild(
        _ source: [UInt8], tags: [ICCProfile.Tag], payloads: [Int: [UInt8]] = [:], description: String, copyright: String
    ) -> [UInt8] {
        var entries = tags.map {
            (signature: $0.signature, payload: payloads[$0.offset] ?? Array(source[$0.offset..<$0.offset + $0.length]), key: $0.offset << 32 | $0.length)
        }
        let replacements = [("desc", textDescription(description)), ("cprt", text(copyright))]
        for (signature, payload) in replacements {
            if let index = entries.firstIndex(where: { $0.signature == signature }) {
                entries[index] = (signature, payload, -1 - index)
            } else {
                entries.append((signature, payload, -1 - entries.count))
            }
        }

        var output = Array(source[0..<128])
        for i in 84..<100 { output[i] = 0 }  // v2 profiles carry no profile ID
        output += be32(UInt32(entries.count))
        let tableStart = output.count
        output += [UInt8](repeating: 0, count: 12 * entries.count)

        var placed = [Int: Int]()  // original (offset, length) -> new offset, so shared payloads stay shared
        for (index, entry) in entries.enumerated() {
            let offset: Int
            if let existing = placed[entry.key] {
                offset = existing
            } else {
                while output.count % 4 != 0 { output.append(0) }
                offset = output.count
                output += entry.payload
                placed[entry.key] = offset
            }
            let row = tableStart + 12 * index
            output.replaceSubrange(row..<row + 12, with: Array(entry.signature.utf8.prefix(4)) + be32(UInt32(offset)) + be32(UInt32(entry.payload.count)))
        }
        output.replaceSubrange(0..<4, with: be32(UInt32(output.count)))
        return output
    }

    /// ICC v2 textDescriptionType with an ASCII description and empty Unicode/ScriptCode parts.
    static func textDescription(_ value: String) -> [UInt8] {
        let ascii: [UInt8] = Array(asciiOnly(value).utf8) + [0]
        var payload: [UInt8] = Array("desc".utf8) + [0, 0, 0, 0]
        payload += be32(UInt32(ascii.count))
        payload += ascii
        payload += [UInt8](repeating: 0, count: 8)  // Unicode language code + count
        payload += [UInt8](repeating: 0, count: 3 + 67)  // ScriptCode code, count, fixed 67-byte field
        return payload
    }

    static func text(_ value: String) -> [UInt8] {
        Array("text".utf8) + [0, 0, 0, 0] + Array(asciiOnly(value).utf8) + [0]
    }

    static func asciiOnly(_ value: String) -> String {
        String(value.unicodeScalars.map { $0.isASCII && $0.value >= 32 ? Character($0) : "?" })
    }

    static func be32(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }
}
