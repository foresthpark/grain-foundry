import Foundation
import Testing
@testable import GrainFoundryApp

@Test func looksInstallChecksTheArchiveThenUnpacksIt() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    let look = root.appending(path: "HaldCLUT/Color/Kodak/Kodak Portra 400 2.png")
    try files.createDirectory(at: look.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("clut".utf8).write(to: look)
    let zip = root.appending(path: "HaldCLUT.zip")
    func makeZip() throws {
        let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-c", "-k", "--keepParent", root.appending(path: "HaldCLUT").path, zip.path])
        ditto.waitUntilExit()
    }
    let destination = root.appending(path: "Support/Looks")

    try makeZip()
    #expect(throws: LooksDownloadError.self) { try LooksDownload.install(zip: zip, expectedSHA256: "wrong", into: destination) }
    #expect(!files.fileExists(atPath: destination.path))

    try makeZip()
    let folder = try LooksDownload.install(zip: zip, expectedSHA256: LooksDownload.sha256(of: zip), into: destination)
    #expect(files.fileExists(atPath: folder.appending(path: "Color/Kodak/Kodak Portra 400 2.png").path))
    #expect(!files.fileExists(atPath: zip.path))
}
