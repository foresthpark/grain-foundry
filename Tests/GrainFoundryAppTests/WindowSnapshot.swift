import AppKit
import SwiftUI
import Testing
@testable import GrainFoundryApp

/// Renders the main window to PNGs for design review: GF_SNAPSHOT_DIR=/path swift test --filter windowSnapshot
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["GF_SNAPSHOT_DIR"] != nil))
func windowSnapshot() async throws {
    let folder = URL(filePath: ProcessInfo.processInfo.environment["GF_SNAPSHOT_DIR"]!)
    let model = FoundryModel()
    let root = NavigationSplitView { CameraSidebar(model: model) } detail: { LookBrowser(model: model) }
        .preferredColorScheme(.dark).tint(Theme.ember)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820), styleMask: [.titled, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
    window.contentViewController = NSHostingController(rootView: root)
    window.setContentSize(NSSize(width: 1280, height: 820))
    window.orderFrontRegardless()
    await model.load()
    model.openLooksFolder(URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../HaldCLUT").standardized)
    model.selectedCamera = ProcessInfo.processInfo.environment["GF_SNAPSHOT_CAMERA"] ?? "SonyA7M5"
    model.cameraChanged()
    if let photo = ProcessInfo.processInfo.environment["GF_SNAPSHOT_PHOTO"] { await model.usePreview(photo: URL(filePath: photo)) }
    model.selectAll(model.stocks.filter { $0.brand == "Agfa" && $0.category == "Color" })
    try await Task.sleep(for: .seconds(Double(ProcessInfo.processInfo.environment["GF_SNAPSHOT_WAIT"] ?? "8")!))
    try snapshot(window, to: folder.appending(path: "window.png"))

    guard model.previewPhoto != nil else { return }
    let stock = try #require(model.stocks.first { $0.name == "Portra 400" })
    let compare = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 840), styleMask: [.titled], backing: .buffered, defer: false)
    compare.contentViewController = NSHostingController(rootView: LookCompareSheet(stock: stock, model: model).preferredColorScheme(.dark))
    compare.orderFrontRegardless()
    try await Task.sleep(for: .seconds(4))
    try snapshot(compare, to: folder.appending(path: "compare.png"))
}

@MainActor private func snapshot(_ window: NSWindow, to url: URL) throws {
    let view = window.contentView!.superview!
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}
