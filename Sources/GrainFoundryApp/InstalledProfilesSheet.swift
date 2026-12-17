import SwiftUI

/// The Grain Foundry profiles in ~/Library/ColorSync/Profiles, by camera, with a way to remove them.
struct InstalledProfilesSheet: View {
    let model: FoundryModel
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String> = []

    private var byCamera: [(camera: Camera, names: [String])] {
        Dictionary(grouping: model.installedNames) { String($0.prefix { $0 != "-" }) }
            .map { (Camera(prefix: $0.key), $0.value) }
            .sorted { "\($0.camera.brand) \($0.camera.model)".localizedStandardCompare("\($1.camera.brand) \($1.camera.model)") == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.installedNames.isEmpty {
                ContentUnavailableView("No profiles installed yet", systemImage: "tray",
                                       description: Text("Profiles you install appear here, grouped by camera."))
            } else {
                List(selection: $selection) {
                    ForEach(byCamera, id: \.camera.prefix) { group in
                        Section("\(group.camera.brand) \(group.camera.model)") {
                            ForEach(group.names, id: \.self) { name in
                                Text(name.replacingOccurrences(of: "\(group.camera.prefix)-GF ", with: ""))
                            }
                        }
                    }
                }
            }
            Divider()
            HStack {
                Button("Show in Finder") { model.revealInFinder([FoundryModel.installFolder]) }
                Spacer()
                Button("Move to Trash") {
                    Task {
                        await model.moveToTrash(Array(selection))
                        selection = []
                    }
                }
                .disabled(selection.isEmpty)
                .help("Removes the selected profiles. Restart Capture One afterwards.")
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 520, height: 480)
        .navigationTitle("Installed Profiles")
        .onAppear { model.refreshInstalled() }
    }
}
