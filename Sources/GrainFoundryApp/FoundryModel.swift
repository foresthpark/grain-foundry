import AppKit
import GrainFoundryCore
import Observation
import UniformTypeIdentifiers

/// Progress and outcome of one Install press.
struct InstallRun {
    let cameraModel: String
    let total: Int
    let startedAt = Date()
    var installed: [URL] = []
    var failures: [(name: String, reason: String)] = []
    var isFinished = false
    var completed: Int { installed.count + failures.count }

    /// Seconds left at the pace so far; nil until a few profiles are done.
    var secondsRemaining: Double? {
        guard completed >= 3, !isFinished else { return nil }
        return Date().timeIntervalSince(startedAt) / Double(completed) * Double(total - completed)
    }
}

/// App state: the camera and film looks the user picked, and the profiles made from them.
@MainActor @Observable
final class FoundryModel {
    nonisolated static let installFolder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/ColorSync/Profiles")
    private enum Key { static let looksFolder = "looksFolder", camera = "camera", previewPhoto = "previewPhoto", recentPhotos = "recentPhotos", strength = "strength", frameWidth = "frameWidth" }
    private let defaults = UserDefaults.standard

    private(set) var installation: CaptureOneInstallation?
    private(set) var loadError: String?
    private(set) var brands: [CameraBrand] = []
    private var profilesByCamera: [String: [BaseProfile]] = [:]
    var selectedCamera: String?
    var selectedBases: Set<String> = []

    private(set) var looksFolder: URL?
    private(set) var stocks: [FilmStock] = []
    var selectedLooks: Set<URL> = []
    /// Whole percents only: the slider moves freely, profiles and previews use the rounded value.
    var strengthPercent: Double {
        didSet {
            if strengthPercent != strengthPercent.rounded() { strengthPercent = strengthPercent.rounded() }
            defaults.set(strengthPercent, forKey: Key.strength)
        }
    }

    let previews = LookPreviewRenderer()
    private(set) var previewPhoto: URL?
    private(set) var ungradedPreviews: [LookPreviewRenderer.Size: CGImage] = [:]
    var ungradedPreview: CGImage? { ungradedPreviews[.frame] }
    /// Contact-sheet frame width in points, from the toolbar's zoom buttons.
    var frameWidth: Double { didSet { defaults.set(frameWidth, forKey: Key.frameWidth) } }
    static let frameWidths: ClosedRange<Double> = 180...420
    private(set) var previewError: String?
    /// The saved preview photo was moved or deleted since last launch.
    private(set) var isPreviewPhotoMissing = false
    /// Newest first, at most five, only files that still exist.
    private(set) var recentPhotos: [URL] = []

    /// File names (without extension) of Grain Foundry profiles in the install folder.
    private(set) var installedNames: [String] = []
    private(set) var run: InstallRun?
    private var installTask: Task<Void, Never>?
    var isInstalling: Bool { installTask != nil }

    init() {
        strengthPercent = defaults.object(forKey: Key.strength) as? Double ?? 100
        frameWidth = defaults.object(forKey: Key.frameWidth) as? Double ?? 200
        selectedCamera = defaults.string(forKey: Key.camera)
        recentPhotos = (defaults.stringArray(forKey: Key.recentPhotos) ?? []).map { URL(filePath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    var camera: Camera? { selectedCamera.map(Camera.init(prefix:)) }
    var bases: [BaseProfile] { selectedCamera.flatMap { profilesByCamera[$0] } ?? [] }
    var selectedBaseProfiles: [BaseProfile] { bases.filter { selectedBases.contains($0.name) } }
    var plannedCount: Int { selectedBaseProfiles.count * selectedLooks.count }

    func load() async {
        if let path = defaults.string(forKey: Key.looksFolder) { openLooksFolder(URL(filePath: path)) }
        if let saved = defaults.string(forKey: Key.previewPhoto).map({ URL(filePath: $0) }) {
            if FileManager.default.fileExists(atPath: saved.path) { await usePreview(photo: saved) } else { isPreviewPhotoMissing = true }
        }
        refreshInstalled()
        guard let found = CaptureOneInstallation.discover().first else {
            loadError = "Grain Foundry looks for Capture One in Applications. Install Capture One 16 or move it there, then reopen Grain Foundry."
            return
        }
        installation = found
        // Parsing ~1,450 profiles takes a moment; keep it off the main thread.
        let profiles = await Task.detached { try? found.inputProfiles() }.value ?? []
        profilesByCamera = Dictionary(grouping: profiles.filter { $0.unsupportedReason == nil }, by: \.cameraPrefix)
        brands = CameraBrand.grouping(profilesByCamera.keys)
        if selectedCamera.map({ profilesByCamera[$0] == nil }) ?? false { selectedCamera = nil }
        cameraChanged()
    }

    func cameraChanged() {
        defaults.set(selectedCamera, forKey: Key.camera)
        let generic = bases.filter { $0.variant.localizedCaseInsensitiveContains("generic") }
        selectedBases = Set((generic.isEmpty ? Array(bases.prefix(1)) : generic).map(\.name))
    }

    func openLooksFolder(_ folder: URL) {
        looksFolder = folder
        stocks = FilmStock.grouping(LookLibrary.looks(in: folder), under: folder)
        selectedLooks = selectedLooks.intersection(stocks.flatMap { $0.variants.map(\.url) })
        defaults.set(folder.path, forKey: Key.looksFolder)
    }

    func usePreview(photo: URL) async {
        do {
            ungradedPreviews = try await previews.usePreview(photo: photo)
            previewPhoto = photo
            previewError = nil
            isPreviewPhotoMissing = false
            recentPhotos = Array(([photo] + recentPhotos.filter { $0 != photo }).prefix(5))
            defaults.set(photo.path, forKey: Key.previewPhoto)
            defaults.set(recentPhotos.map(\.path), forKey: Key.recentPhotos)
        } catch {
            previewError = error.localizedDescription
        }
    }

    /// For drops: only files the system knows as images become the preview photo.
    nonisolated static func isImageFile(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    // MARK: - Selection

    func isSelected(_ stock: FilmStock) -> Bool { stock.variants.contains { selectedLooks.contains($0.url) } }

    /// A click on a stock selects its normal version, or clears every version already picked.
    func toggle(_ stock: FilmStock) {
        if isSelected(stock) { stock.variants.forEach { selectedLooks.remove($0.url) } } else { selectedLooks.insert(stock.standard.url) }
    }

    func toggle(_ variant: LookVariant) {
        if selectedLooks.remove(variant.url) == nil { selectedLooks.insert(variant.url) }
    }

    func allSelected(_ stocks: [FilmStock]) -> Bool { !stocks.isEmpty && stocks.allSatisfy(isSelected) }
    func selectedCount(in stocks: [FilmStock]) -> Int { stocks.filter(isSelected).count }
    func versionCount(of stocks: [FilmStock]) -> Int { stocks.reduce(0) { $0 + $1.variants.count } }

    /// Every version of every stock (− and + included), or only each stock's normal version.
    func selectAll(_ stocks: [FilmStock], normalVersionsOnly: Bool = false) {
        for stock in stocks {
            if normalVersionsOnly { selectedLooks.insert(stock.standard.url) } else { stock.variants.forEach { selectedLooks.insert($0.url) } }
        }
    }

    func deselectAll(_ stocks: [FilmStock]) { stocks.flatMap(\.variants).forEach { selectedLooks.remove($0.url) } }

    /// Cameras the user has installed looks for, plus the one open now: quick access above the full list.
    var yourCameras: [Camera] {
        let prefixes = Set(installedNames.map { String($0.prefix { $0 != "-" }) }).union(selectedCamera.map { [$0] } ?? [])
        return prefixes.filter { profilesByCamera[$0] != nil }.map(Camera.init(prefix:))
            .sorted { "\($0.brand) \($0.model)".localizedStandardCompare("\($1.brand) \($1.model)") == .orderedAscending }
    }

    // MARK: - Installed profiles

    func refreshInstalled() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.installFolder, includingPropertiesForKeys: nil)) ?? []
        installedNames = files.filter { $0.pathExtension == "icm" && $0.lastPathComponent.contains("-GF ") }.map { LookLibrary.name(of: $0) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func installedProfiles(for cameraPrefix: String) -> [String] { installedNames.filter { $0.hasPrefix(cameraPrefix + "-GF ") } }

    func isInstalled(_ variant: LookVariant) -> Bool {
        guard let selectedCamera else { return false }
        return installedNames.contains { $0.hasPrefix("\(selectedCamera)-GF \(variant.fileName) ") }
    }

    func moveToTrash(_ names: [String]) async {
        let urls = names.map { Self.installFolder.appending(path: $0 + ".icm") }
        _ = try? await NSWorkspace.shared.recycle(urls)
        refreshInstalled()
    }

    func revealInFinder(_ urls: [URL]) { NSWorkspace.shared.activateFileViewerSelecting(urls) }

    // MARK: - Installing

    func install() {
        guard let camera else { return }
        let strength = Int(strengthPercent.rounded())
        let looks = stocks.flatMap(\.variants).map(\.url).filter(selectedLooks.contains)
        let jobs = looks.flatMap { look in
            selectedBaseProfiles.map { base in
                (name: LookLibrary.profileName(base: base, look: LookLibrary.name(of: look), strengthPercent: strength), base: base, look: look)
            }
        }
        run = InstallRun(cameraModel: "\(camera.brand) \(camera.model)", total: jobs.count)
        // Each job holds a decoded Hald (~18 MB); leave a couple of cores for the UI and Capture One.
        let parallelJobs = max(2, ProcessInfo.processInfo.activeProcessorCount - 2)
        installTask = Task {
            await withTaskGroup(of: (String, Result<URL, any Error>).self) { group in
                var nextJob = 0
                func startNextJob() {
                    guard nextJob < jobs.count, !Task.isCancelled else { return }
                    let job = jobs[nextJob]
                    nextJob += 1
                    group.addTask {
                        (job.name, Result { try Self.makeProfile(base: job.base, look: job.look, strengthPercent: strength, name: job.name) })
                    }
                }
                for _ in 0..<parallelJobs { startNextJob() }
                while let (name, result) = await group.next() {
                    switch result {
                    case .success(let url): run?.installed.append(url)
                    case .failure(let error): run?.failures.append((name, error.localizedDescription))
                    }
                    startNextJob()
                }
            }
            run?.isFinished = true
            installTask = nil
            refreshInstalled()
        }
    }

    func cancelInstall() { installTask?.cancel() }
    func dismissRun() { run = nil }

    /// Composes, checks with ColorSync, then installs where Capture One looks for user profiles.
    nonisolated private static func makeProfile(base: BaseProfile, look: URL, strengthPercent: Int, name: String) throws -> URL {
        let result = try ProfileComposer.compose(
            base: try ICCProfile(contentsOf: base.url), look: try HaldCLUT(contentsOf: look), strengthPercent: strengthPercent,
            description: name, lookCredit: LookLibrary.credit(for: look))
        try ColorSyncValidator.validate(result.bytes)
        try FileManager.default.createDirectory(at: installFolder, withIntermediateDirectories: true)
        let destination = installFolder.appending(path: name + ".icm")
        // ponytail: replaces an earlier Grain Foundry profile of the same name; every name carries "-GF".
        try Data(result.bytes).write(to: destination, options: .atomic)
        return destination
    }
}
