import SwiftUI

/// Sidebar: the installed Capture One's cameras, grouped by maker. Clicking a maker opens or closes its list.
struct CameraSidebar: View {
    @Bindable var model: FoundryModel
    @State private var search = ""
    @State private var expandedBrands: Set<String> = []

    private var isSearching: Bool { !search.isEmpty }

    private var visibleBrands: [CameraBrand] {
        guard isSearching else { return model.brands }
        return model.brands.compactMap { brand in
            if brand.name.localizedCaseInsensitiveContains(search) { return brand }
            let cameras = brand.cameras.filter { $0.model.localizedCaseInsensitiveContains(search) || $0.prefix.localizedCaseInsensitiveContains(search) }
            return cameras.isEmpty ? nil : CameraBrand(name: brand.name, cameras: cameras)
        }
    }

    var body: some View {
        content
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
            .safeAreaInset(edge: .bottom) { installationFooter }
    }

    @ViewBuilder private var content: some View {
        if let error = model.loadError {
            ContentUnavailableView("Capture One not found", systemImage: "camera", description: Text(error))
        } else if model.brands.isEmpty {
            ProgressView("Reading Capture One's cameras…").controlSize(.small).frame(maxHeight: .infinity)
        } else {
            List(selection: $model.selectedCamera) {
                if !isSearching && !model.yourCameras.isEmpty {
                    Section("Your Cameras") {
                        ForEach(model.yourCameras) { cameraRow($0, showsBrand: true) }
                    }
                }
                ForEach(visibleBrands) { brand in
                    Section {
                        if isSearching || expandedBrands.contains(brand.name) {
                            ForEach(brand.cameras) { cameraRow($0, showsBrand: false) }
                        }
                    } header: {
                        MakerHeader(brand: brand, isExpanded: isSearching || expandedBrands.contains(brand.name)) { toggle(brand.name) }
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "Search cameras")
            .overlay { if visibleBrands.isEmpty { ContentUnavailableView.search(text: search) } }
            .onAppear { if let brand = model.camera?.brand { expandedBrands.insert(brand) } }
            .onChange(of: model.selectedCamera) { if let brand = model.camera?.brand { expandedBrands.insert(brand) } }
        }
    }

    private func cameraRow(_ camera: Camera, showsBrand: Bool) -> some View {
        Text(showsBrand ? "\(camera.brand) \(camera.model)" : camera.model)
            .badge(model.installedProfiles(for: camera.prefix).count)
            .help("\(camera.brand) \(camera.model) · Capture One profile \(camera.prefix)")
            .tag(camera.prefix)
    }

    private func toggle(_ brand: String) {
        withAnimation(.snappy(duration: 0.2)) {
            if expandedBrands.remove(brand) == nil { expandedBrands.insert(brand) }
        }
    }

    private var installationFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: model.installation == nil ? "circle.dotted" : "checkmark.circle.fill")
                .foregroundStyle(model.installation == nil ? Color.secondary : Color.green)
            Text(model.installation.map { "Capture One \($0.version)" } ?? "Looking for Capture One…")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// A maker's row: the whole row opens and closes its cameras, with a chevron showing which way.
private struct MakerHeader: View {
    let brand: CameraBrand
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 10)
                Text(brand.name)
                Spacer()
                Text("\(brand.cameras.count)").monospacedDigit().foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(brand.name), \(brand.cameras.count) cameras")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint("Shows or hides this maker's cameras")
    }
}
