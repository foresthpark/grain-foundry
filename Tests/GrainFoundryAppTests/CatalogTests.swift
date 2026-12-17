import Foundation
import Testing
@testable import GrainFoundryApp

@Test func filmStocksGroupVersionsAndKeepLoneFiles() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let kodak = root.appending(path: "Color/Kodak"), ilford = root.appending(path: "Black-and-White/Ilford")
    for folder in [kodak, ilford] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    defer { try? FileManager.default.removeItem(at: root) }
    let files = ["Kodak Portra 400 1 -", "Kodak Portra 400 2", "Kodak Portra 400 3 +", "Kodak Portra 400 4 ++", "Kodak Ektar 100", "Kodak Gold 2"]
        .map { kodak.appending(path: "\($0).png") } + [ilford.appending(path: "Ilford HP5 Plus 400.png")]

    let stocks = FilmStock.grouping(files, under: root)

    let portra = try #require(stocks.first { $0.name == "Portra 400" })
    #expect(portra.category == "Color" && portra.brand == "Kodak")
    #expect(portra.variants.map(\.label) == ["−", "Normal", "+", "++"])
    #expect(portra.standard.fileName == "Kodak Portra 400 2")
    #expect(stocks.contains { $0.name == "Gold 2" && $0.variants.count == 1 })
    #expect(stocks.contains { $0.name == "HP5 Plus 400" && $0.category == "Black-and-White" })
    #expect(stocks.count == 4)
}

@Test func camerasGroupByMaker() {
    #expect(Camera(prefix: "SonyA7M5").brand == "Sony" && Camera(prefix: "SonyA7M5").model == "A7M5")
    #expect(Camera(prefix: "PhaseOneIQ4150MP").brand == "Phase One")
    #expect(Camera(prefix: "OmdsOM1mk2").brand == "OM System")
    #expect(Camera(prefix: "FileSystemJpeg").brand == "Other")
    #expect(CameraBrand.grouping(["SonyA1", "FileSystemPng", "CanonEOSR5"]).map(\.name) == ["Canon", "Sony", "Other"])
}
