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
                CameraSidebar(model: model)
            } detail: {
                LookBrowser(model: model)
            }
            .frame(minWidth: 900, minHeight: 600)
            .preferredColorScheme(.dark)
            .tint(Theme.ember)
            .task { await model.load() }
            .onChange(of: model.selectedCamera) { model.cameraChanged() }
        }
        .defaultSize(width: 1280, height: 820)
    }
}
