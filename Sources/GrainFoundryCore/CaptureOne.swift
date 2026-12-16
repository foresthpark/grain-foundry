import Foundation

/// Read-only access to a Capture One installation's bundled camera input profiles.
public struct CaptureOneInstallation: Sendable {
    public let appURL: URL
    public let version: String
    public let inputProfilesURL: URL

    // Known locations inside the bundle; 16.x uses ImageProcessing, older builds ImageCore/AppCore.
    static let inputProfileRoots = ["ImageProcessing", "ImageCore", "AppCore"].map {
        "Contents/Frameworks/\($0).framework/Versions/A/Resources/Profiles/Input"
    }

    public init(appURL: URL) throws {
        let info = NSDictionary(contentsOf: appURL.appending(path: "Contents/Info.plist"))
        guard let bundleID = info?["CFBundleIdentifier"] as? String,
              bundleID.hasPrefix("com.captureone") || bundleID.hasPrefix("com.phaseone"),
              let root = Self.inputProfileRoots.map({ appURL.appending(path: $0) }).first(where: { FileManager.default.fileExists(atPath: $0.path) })
        else { throw FoundryError.captureOneNotFound }
        self.appURL = appURL
        version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        inputProfilesURL = root
    }

    /// Capture One apps in /Applications and ~/Applications, newest version first.
    public static func discover() -> [CaptureOneInstallation] {
        let folders = [URL(filePath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")]
        return folders
            .flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .filter { $0.lastPathComponent.hasPrefix("Capture One") && $0.pathExtension == "app" }
            .compactMap { try? CaptureOneInstallation(appURL: $0) }
            .sorted { $0.version.compare($1.version, options: .numeric) == .orderedDescending }
    }

    public func inputProfiles() throws -> [BaseProfile] {
        try FileManager.default.contentsOfDirectory(at: inputProfilesURL, includingPropertiesForKeys: nil)
            .filter { ["icc", "icm"].contains($0.pathExtension.lowercased()) }
            .map(BaseProfile.init(url:))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Resolves `FujiX100VI-Generic` (with or without extension) to a bundled profile.
    public func profile(named name: String) -> URL? {
        ["", ".icm", ".icc"].map { inputProfilesURL.appending(path: name + $0) }
            .first { FileManager.default.fileExists(atPath: $0.path) && !$0.hasDirectoryPath }
    }
}

/// A base camera profile and whether Grain Foundry can compose with it.
public struct BaseProfile: Sendable {
    public let url: URL
    /// File stem, e.g. `FujiX100VI-Generic`. Capture One groups profiles by the part before the first `-`.
    public let name: String
    public let cameraPrefix: String
    public let variant: String
    public let unsupportedReason: String?

    public init(url: URL) {
        self.url = url
        name = url.deletingPathExtension().lastPathComponent
        let parts = name.split(separator: "-", maxSplits: 1)
        cameraPrefix = parts.first.map(String.init) ?? name
        variant = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""
        do {
            _ = try ICCProfile(contentsOf: url)
            unsupportedReason = nil
        } catch {
            unsupportedReason = "\(error)"
        }
    }
}
