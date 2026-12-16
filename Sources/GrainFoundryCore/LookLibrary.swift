import Foundation

/// Finds Hald CLUT looks on disk and names the profiles made from them. Shared by the CLI and the app.
public enum LookLibrary {
    /// Every PNG under `folder`, searched recursively, in Finder order.
    public static func looks(in folder: URL) -> [URL] {
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return (walker?.allObjects as? [URL] ?? []).filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    public static func name(of look: URL) -> String { look.deletingPathExtension().lastPathComponent }

    /// Credits the RawTherapee collection only when the look sits under that collection's README.
    public static func credit(for look: URL) -> String {
        var folder = look.deletingLastPathComponent()
        while folder.pathComponents.count > 1 {
            let readme = (try? String(contentsOf: folder.appending(path: "README.txt"), encoding: .utf8)) ?? ""
            if readme.contains("RawTherapee Film Simulation Collection") {
                return "Look: \(name(of: look)), RawTherapee Film Simulation Collection (CC BY-SA 4.0, Pat David, Pavlov Dmitry, Michael Ezra)"
            }
            folder = folder.deletingLastPathComponent()
        }
        return "Look: \(name(of: look)) (source and license not recorded)"
    }

    /// `FujiX100VI-GF Portra 400 Generic 100`: the camera prefix keeps it in the camera's group in Capture One.
    public static func profileName(base: BaseProfile, look: String, strengthPercent: Int, suffix: String = "") -> String {
        let variant = base.variant.isEmpty ? "" : " \(base.variant)"
        return safeFileName("\(base.cameraPrefix)-GF \(look)\(variant) \(strengthPercent)\(suffix)")
    }

    static func safeFileName(_ name: String) -> String {
        String(name.precomposedStringWithCanonicalMapping.map { "/:\\".contains($0) || $0.isNewline ? "_" : $0 }.prefix(200))
    }
}
