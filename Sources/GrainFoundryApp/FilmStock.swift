import Foundation
import GrainFoundryCore

/// One version of a film stock: a single Hald CLUT file.
struct LookVariant: Identifiable, Hashable {
    let url: URL
    /// Short chip label: "−", "Normal", "+", "Alt"…
    let label: String
    var id: URL { url }
    var fileName: String { LookLibrary.name(of: url) }
}

/// A film stock and its versions, e.g. Fuji 400H in −, normal, + and ++.
struct FilmStock: Identifiable, Hashable {
    let name: String
    /// Folder grouping inside the looks folder: "Color", "Black-and-White"…
    let category: String
    /// Maker folder: "Kodak", "Fuji"… (empty when looks sit directly in a category folder).
    let brand: String
    let variants: [LookVariant]
    var id: String { "\(category)/\(brand)/\(name)" }

    /// The version a single click selects: the one without a − or + marker.
    var standard: LookVariant { variants.first { $0.label == "Normal" } ?? variants[variants.count / 2] }

    static func grouping(_ looks: [URL], under root: URL) -> [FilmStock] {
        let rootDepth = root.standardizedFileURL.pathComponents.count
        let parsed = looks.map { url -> (url: URL, base: String?, marker: String?, folders: [String]) in
            let folders = Array(url.standardizedFileURL.deletingLastPathComponent().pathComponents.dropFirst(rootDepth))
            // RawTherapee names versions "Fuji 400H 1 -", "… 2", "… 3 +", "… 4 ++" (and "4 Alt").
            let match = LookLibrary.name(of: url).wholeMatch(of: /^(.+) \d( (--|-|\+\+|\+|Alt))?$/)
            return (url, match.map { String($0.1) }, match?.3.map(String.init), folders)
        }
        let groups = Dictionary(grouping: parsed) { item in item.folders.joined(separator: "/") + "/" + (item.base ?? LookLibrary.name(of: item.url)) }
        return groups.values.flatMap { items -> [FilmStock] in
            // A lone numbered file is not a version family; keep its full name.
            let isFamily = items.count > 1 && items.allSatisfy { $0.base != nil }
            let first = items[0]
            let category = first.folders.first ?? "Other"
            let brand = first.folders.dropFirst().first ?? ""
            if !isFamily {
                return items.map { FilmStock(name: displayName(LookLibrary.name(of: $0.url), brand: brand), category: category, brand: brand,
                                             variants: [LookVariant(url: $0.url, label: "Normal")]) }
            }
            let variants = items.sorted { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending }
                .map { LookVariant(url: $0.url, label: label(for: $0.marker)) }
            return [FilmStock(name: displayName(first.base!, brand: brand), category: category, brand: brand, variants: variants)]
        }
        .sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }

    private static func label(for marker: String?) -> String {
        switch marker {
        case "--": "−−"
        case "-": "−"
        case "+": "+"
        case "++": "++"
        case "Alt": "Alt"
        default: "Normal"
        }
    }

    /// "Kodak Portra 400" in the Kodak folder reads as "Portra 400"; the maker is printed separately.
    private static func displayName(_ name: String, brand: String) -> String {
        guard !brand.isEmpty, name.hasPrefix(brand + " ") else { return name }
        return String(name.dropFirst(brand.count + 1))
    }
}
