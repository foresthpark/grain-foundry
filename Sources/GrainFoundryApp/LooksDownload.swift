import CryptoKit
import Foundation
import Observation

/// Fetches the RawTherapee Film Simulation Collection (CC BY-SA 4.0) and unpacks it where Grain Foundry keeps its looks.
@MainActor @Observable
final class LooksDownload {
    enum Phase: Equatable { case idle, downloading, paused, installing, failed(String) }

    // An unmodified mirror of rawtherapee.com/shared/HaldCLUT.zip on our releases: spares RawTherapee's server, and the URL
    // and checksum stay fixed even if their site moves.
    // GF_LOOKS_URL points a test run at another copy, e.g. a file:// URL to dist/HaldCLUT.zip.
    static let source = ProcessInfo.processInfo.environment["GF_LOOKS_URL"].flatMap(URL.init(string:))
        ?? URL(string: "https://github.com/foresthpark/grain-foundry/releases/download/looks-2015-09-20/HaldCLUT.zip")!
    /// Nil only for a GF_LOOKS_URL test copy given without GF_LOOKS_SHA256: other copies of the collection differ byte-for-byte.
    nonisolated static let sha256: String? = ProcessInfo.processInfo.environment["GF_LOOKS_SHA256"]
        ?? (ProcessInfo.processInfo.environment["GF_LOOKS_URL"] == nil ? "0ffca81f30c72d7bbb85adab0ed98bbdeb0e1034cd6f5986f9f993bb66999dc2" : nil)
    static let byteCount: Int64 = 421_602_289
    nonisolated static let destination = URL.applicationSupportDirectory.appending(path: "Grain Foundry/Looks", directoryHint: .isDirectory)

    private(set) var phase = Phase.idle
    private(set) var fraction = 0.0
    /// Kept after a pause or a dropped connection, so the next start continues where it stopped.
    private var resumeData: Data?
    private var task: Task<Void, Never>?

    /// Starts or resumes the download; `finished` receives the unpacked looks folder.
    func start(finished: @escaping @MainActor (URL) -> Void) {
        guard task == nil else { return }
        phase = .downloading
        task = Task {
            let reporter = ProgressReporter { value in Task { @MainActor [weak self] in self?.fraction = value } }
            do {
                let (zip, response) = if let resumeData {
                    try await URLSession.shared.download(resumeFrom: resumeData, delegate: reporter)
                } else {
                    try await URLSession.shared.download(from: Self.source, delegate: reporter)
                }
                // A missing file still "downloads" as GitHub's error page, so check the status before the checksum.
                if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
                    try? FileManager.default.removeItem(at: zip)
                    throw LooksDownloadError.unavailable(status)
                }
                resumeData = nil
                phase = .installing
                let folder = try await Task.detached { try Self.install(zip: zip, expectedSHA256: Self.sha256, into: Self.destination) }.value
                phase = .idle
                finished(folder)
            } catch {
                resumeData = (error as? URLError)?.downloadTaskResumeData ?? resumeData
                phase = Task.isCancelled ? .paused : .failed(error.localizedDescription)
            }
            task = nil
        }
    }

    func pause() { task?.cancel() }

    /// Checks the archive against its pinned checksum, unpacks it, and swaps it into `destination` in one move.
    nonisolated static func install(zip: URL, expectedSHA256: String?, into destination: URL) throws -> URL {
        let files = FileManager.default
        defer { try? files.removeItem(at: zip) }
        if let expectedSHA256 {
            guard try sha256(of: zip) == expectedSHA256 else { throw LooksDownloadError.damaged }
        }
        let staging = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: staging) }
        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, staging.path]
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw LooksDownloadError.unpackFailed }
        // The archive holds one top folder (ours is "HaldCLUT"); take whatever it's named.
        let topLevel = try files.contentsOfDirectory(at: staging, includingPropertiesForKeys: [.isDirectoryKey])
            .filter { !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != "__MACOSX" }
        let unpacked = topLevel.count == 1 && topLevel[0].hasDirectoryPath ? topLevel[0] : staging
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if files.fileExists(atPath: destination.path) {
            _ = try files.replaceItemAt(destination, withItemAt: unpacked)
        } else {
            try files.moveItem(at: unpacked, to: destination)
        }
        return destination
    }

    nonisolated static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

enum LooksDownloadError: LocalizedError {
    case damaged, unpackFailed, unavailable(Int)

    var errorDescription: String? {
        switch self {
        case .unavailable(let status): "The film looks aren't available to download right now (server said \(status)). Try again later, or choose a folder you already have."
        case .damaged: "The download was damaged on the way. Try again."
        case .unpackFailed: "The film looks couldn't be unpacked. Check there's about 1 GB free, then try again."
        }
    }
}

/// Relays a download task's progress, about every half percent, without flooding the main actor.
private final class ProgressReporter: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let report: @Sendable (Double) -> Void
    private var observation: NSKeyValueObservation?
    private var lastReported = -1.0

    init(report: @escaping @Sendable (Double) -> Void) { self.report = report }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            guard let self, progress.fractionCompleted - lastReported >= 0.005 else { return }
            lastReported = progress.fractionCompleted
            report(progress.fractionCompleted)
        }
    }
}
