import AppKit
import SwiftUI

@main
struct GrainFoundryApp: App {
    @State private var model = FoundryModel()

    init() {
        // Launched from `swift run` there is no app bundle, so ask for a Dock icon and focus explicitly.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("Grain Foundry") {
            NavigationSplitView {
                CameraList(model: model)
            } content: {
                LookList(model: model)
            } detail: {
                GeneratePanel(model: model)
            }
            .frame(minWidth: 960, minHeight: 560)
            .task { await model.load() }
        }
    }
}
