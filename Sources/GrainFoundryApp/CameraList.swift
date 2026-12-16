import SwiftUI

/// Sidebar: cameras that have a supported profile in the installed Capture One.
struct CameraList: View {
    @Bindable var model: FoundryModel
    @State private var search = ""

    private var matchingCameras: [String] {
        search.isEmpty ? model.cameras : model.cameras.filter { $0.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Group {
            if let error = model.loadError {
                ContentUnavailableView("Capture One not found", systemImage: "camera", description: Text(error))
            } else if model.installation != nil && model.cameras.isEmpty {
                ProgressView("Reading camera profiles…")
            } else {
                List(matchingCameras, id: \.self, selection: $model.selectedCamera) { Text($0) }
                    .searchable(text: $search, placement: .sidebar, prompt: "Camera")
            }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        .navigationTitle(model.installation.map { "Capture One \($0.version)" } ?? "Grain Foundry")
    }
}
