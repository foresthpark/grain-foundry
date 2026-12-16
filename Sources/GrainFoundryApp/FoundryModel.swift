import AppKit
import GrainFoundryCore
import Observation

/// One profile the app tried to make, shown in the results list.
struct GeneratedProfile: Identifiable {
    let id = UUID()
    let name: String
    let outcome: Result<URL, Error>
}

/// App state: the camera and looks the user picked, and the profiles made from them.
@MainActor @Observable
final class FoundryModel {
    nonisolated static let installFolder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/ColorSync/Profiles")
    private static let looksFolderKey = "looksFolder"

    private(set) var installation: CaptureOneInstallation?
    private(set) var loadError: String?
    /// Supported base profiles grouped by camera prefix (`FujiX100VI` → Generic, ProStandard).
    private(set) var variantsByCamera: [String: [BaseProfile]] = [:]
    var selectedCamera: String? { didSet { selectedVariants = defaultVariants() } }
    var selectedVariants: Set<String> = []

    private(set) var looksFolder: URL?
    private(set) var looks: [URL] = []
    var selectedLooks: Set<URL> = []
    var strengthPercent = 100.0

    private(set) var results: [GeneratedProfile] = []
    private(set) var completedJobs = 0
    private(set) var totalJobs = 0
    private var generation: Task<Void, Never>?
    var isGenerating: Bool { generation != nil }

    var cameras: [String] { variantsByCamera.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
    var variants: [BaseProfile] { selectedCamera.flatMap { variantsByCamera[$0] } ?? [] }
    var plannedJobCount: Int { selectedVariants.count * selectedLooks.count }

    func load() async {
        if let path = UserDefaults.standard.string(forKey: Self.looksFolderKey) { openLooksFolder(URL(filePath: path)) }
        guard let found = CaptureOneInstallation.discover().first else {
            loadError = "Capture One was not found in /Applications or ~/Applications."
            return
        }
        installation = found
        // Parsing ~1,450 profiles takes a moment; keep it off the main thread.
        let profiles = await Task.detached { try? found.inputProfiles() }.value ?? []
        variantsByCamera = Dictionary(grouping: profiles.filter { $0.unsupportedReason == nil }, by: \.cameraPrefix)
    }

    func openLooksFolder(_ folder: URL) {
        looksFolder = folder
        looks = LookLibrary.looks(in: folder)
        selectedLooks = selectedLooks.intersection(looks)
        UserDefaults.standard.set(folder.path, forKey: Self.looksFolderKey)
    }

    func generate() {
        let bases = variants.filter { selectedVariants.contains($0.name) }
        let lookURLs = looks.filter(selectedLooks.contains)
        let strength = Int(strengthPercent.rounded())
        results = []
        completedJobs = 0
        totalJobs = bases.count * lookURLs.count
        generation = Task {
            for lookURL in lookURLs {
                for base in bases {
                    guard !Task.isCancelled else { break }
                    let name = LookLibrary.profileName(base: base, look: LookLibrary.name(of: lookURL), strengthPercent: strength)
                    let outcome = await Task.detached(priority: .userInitiated) {
                        Result { try Self.makeProfile(base: base, lookURL: lookURL, strengthPercent: strength, name: name) }
                    }.value
                    results.append(GeneratedProfile(name: name, outcome: outcome))
                    completedJobs += 1
                }
            }
            generation = nil
        }
    }

    func cancel() { generation?.cancel() }

    func revealInFinder(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    /// Composes, checks with ColorSync, then installs where Capture One looks for user profiles.
    nonisolated private static func makeProfile(base: BaseProfile, lookURL: URL, strengthPercent: Int, name: String) throws -> URL {
        let result = try ProfileComposer.compose(
            base: try ICCProfile(contentsOf: base.url), look: try HaldCLUT(contentsOf: lookURL), strengthPercent: strengthPercent,
            description: name, lookCredit: LookLibrary.credit(for: lookURL))
        try ColorSyncValidator.validate(result.bytes)
        try FileManager.default.createDirectory(at: installFolder, withIntermediateDirectories: true)
        let destination = installFolder.appending(path: name + ".icm")
        // ponytail: replaces an earlier Grain Foundry profile of the same name; every name carries "-GF".
        try Data(result.bytes).write(to: destination, options: .atomic)
        return destination
    }

    private func defaultVariants() -> Set<String> {
        let generic = variants.filter { $0.variant.localizedCaseInsensitiveContains("generic") }
        return Set((generic.isEmpty ? Array(variants.prefix(1)) : generic).map(\.name))
    }
}
