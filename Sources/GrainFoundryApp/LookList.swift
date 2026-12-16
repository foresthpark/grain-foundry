import GrainFoundryCore
import SwiftUI

/// Middle column: the Hald CLUT looks in the chosen folder, ticked to include them.
struct LookList: View {
    @Bindable var model: FoundryModel
    @State private var filter = ""
    @State private var isChoosingFolder = false

    private var visibleLooks: [URL] {
        filter.isEmpty ? model.looks : model.looks.filter { $0.path.localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.looksFolder == nil {
                ContentUnavailableView {
                    Label("No looks folder", systemImage: "film")
                } description: {
                    Text("Choose a folder of Hald CLUT PNGs, such as the RawTherapee film simulation collection.")
                } actions: {
                    Button("Choose Folder…") { isChoosingFolder = true }
                }
            } else {
                lookFilterBar
                List(visibleLooks, id: \.self) { look in
                    Toggle(isOn: binding(for: look)) {
                        VStack(alignment: .leading) {
                            Text(LookLibrary.name(of: look))
                            Text(look.deletingLastPathComponent().lastPathComponent).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 260, ideal: 320)
        .toolbar {
            Button("Choose Looks Folder…", systemImage: "folder") { isChoosingFolder = true }
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { model.openLooksFolder(folder) }
        }
    }

    private var lookFilterBar: some View {
        HStack {
            TextField("Filter looks", text: $filter).textFieldStyle(.roundedBorder)
            Text("\(model.selectedLooks.count) selected").foregroundStyle(.secondary).monospacedDigit()
            Button("Clear") { model.selectedLooks = [] }.disabled(model.selectedLooks.isEmpty)
        }
        .padding(8)
    }

    private func binding(for look: URL) -> Binding<Bool> {
        Binding {
            model.selectedLooks.contains(look)
        } set: { isOn in
            if isOn { model.selectedLooks.insert(look) } else { model.selectedLooks.remove(look) }
        }
    }
}
