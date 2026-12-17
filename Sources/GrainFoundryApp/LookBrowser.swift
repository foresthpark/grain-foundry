import SwiftUI

/// Detail area: the chosen camera, a contact sheet of film looks, and the install tray.
struct LookBrowser: View {
    @Bindable var model: FoundryModel
    @State private var search = ""
    @State private var category = ""
    @State private var isChoosingLooksFolder = false
    @State private var isChoosingPhoto = false
    @State private var isShowingInstalled = false
    @State private var comparedStock: FilmStock?
    @State private var isDropTargeted = false

    /// Color first, then black & white, then any other folders A–Z.
    private var categories: [String] {
        let rank = ["Color": 0, "Black-and-White": 1, "Other": 3]
        return Set(model.stocks.map(\.category)).sorted { (rank[$0] ?? 2, $0) < (rank[$1] ?? 2, $1) }
    }
    private var activeCategory: String { categories.contains(category) ? category : categories.first ?? "" }

    private var visibleStocks: [FilmStock] {
        model.stocks.filter { stock in
            guard search.isEmpty else { return "\(stock.brand) \(stock.name)".localizedCaseInsensitiveContains(search) }
            return stock.category == activeCategory
        }
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { DarkroomBackground() }
            .overlay { if isDropTargeted && model.previewPhoto != nil { dropOverlay } }
            .dropDestination(for: URL.self) { urls, _ in
                guard let photo = urls.first(where: FoundryModel.isImageFile) else { return false }
                Task { await model.usePreview(photo: photo) }
                return true
            } isTargeted: { isDropTargeted = $0 }
            .toolbar { toolbarContent }
            .searchable(text: $search, prompt: "Search film looks")
            .fileImporter(isPresented: $isChoosingLooksFolder, allowedContentTypes: [.folder]) { result in
                if case .success(let folder) = result { model.openLooksFolder(folder) }
            }
            .fileImporter(isPresented: $isChoosingPhoto, allowedContentTypes: [.image]) { result in
                if case .success(let photo) = result { Task { await model.usePreview(photo: photo) } }
            }
            .sheet(isPresented: $isShowingInstalled) { InstalledProfilesSheet(model: model) }
            .sheet(item: $comparedStock) { LookCompareSheet(stock: $0, model: model) }
    }

    @ViewBuilder private var content: some View {
        if let camera = model.camera {
            if model.looksFolder == nil {
                FoundryEmptyState(symbol: "film.stack", title: "Add your film looks",
                                  message: "Grain Foundry uses film looks saved as Hald CLUT images, such as the RawTherapee film simulation collection. Choose the folder they're in.") {
                    Button("Choose Looks Folder…") { isChoosingLooksFolder = true }.buttonStyle(EmberButtonStyle())
                }
            } else {
                ScrollView {
                    CameraHeader(camera: camera, model: model)
                    if model.previewPhoto == nil {
                        PreviewPhotoPrompt(model: model, isDropTargeted: isDropTargeted) { isChoosingPhoto = true }
                    } else {
                        ContactSheet(stocks: visibleStocks, groupByCategory: !search.isEmpty, model: model) { comparedStock = $0 }
                    }
                }
                .overlay { if visibleStocks.isEmpty && !search.isEmpty { ContentUnavailableView.search(text: search) } }
                .scrollContentBackground(.hidden)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if model.previewPhoto != nil {
                        InstallTray(model: model, visibleStocks: visibleStocks, visibleScope: search.isEmpty ? categoryTitle(activeCategory) : "Results")
                    }
                }
            }
        } else if model.loadError == nil {
            FoundryEmptyState(symbol: "camera.aperture", title: "Choose your camera",
                              message: "Film looks are built on Capture One's own profile for your camera, so pick it in the sidebar first.")
        }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if categories.count > 1 && search.isEmpty {
                Picker("Film type", selection: Binding { activeCategory } set: { category = $0 }) {
                    ForEach(categories, id: \.self) { Text(categoryTitle($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
        ToolbarItemGroup {
            ControlGroup {
                Button("Smaller Frames", systemImage: "minus.magnifyingglass") { resizeFrames(by: -40) }
                    .keyboardShortcut("-", modifiers: .command)
                    .disabled(model.frameWidth <= FoundryModel.frameWidths.lowerBound)
                Button("Larger Frames", systemImage: "plus.magnifyingglass") { resizeFrames(by: 40) }
                    .keyboardShortcut("=", modifiers: .command)
                    .disabled(model.frameWidth >= FoundryModel.frameWidths.upperBound)
            }
            .help("Frame size (⌘− / ⌘=)")
            Menu("Preview", systemImage: "photo") {
                Section(model.previewPhoto.map { "Previewing on \($0.lastPathComponent)" } ?? "No preview photo yet") {
                    Button("Choose Preview Photo…") { isChoosingPhoto = true }
                }
                if model.recentPhotos.count > 1 {
                    Section("Recent Photos") {
                        ForEach(model.recentPhotos.dropFirst(), id: \.self) { photo in
                            Button(photo.lastPathComponent) { Task { await model.usePreview(photo: photo) } }
                        }
                    }
                }
                Divider()
                Button("Change Looks Folder…") { isChoosingLooksFolder = true }
            }
            .help("Choose the photo the looks are previewed on. You can also drop a photo onto the window.")
            Button("Installed", systemImage: "tray.full") { isShowingInstalled = true }
                .badge(model.installedNames.count)
                .help("Grain Foundry profiles installed for Capture One")
        }
    }

    private func categoryTitle(_ category: String) -> String { category.replacingOccurrences(of: "-and-", with: " & ") }

    private func resizeFrames(by step: Double) {
        withAnimation(.snappy) {
            model.frameWidth = min(max(model.frameWidth + step, FoundryModel.frameWidths.lowerBound), FoundryModel.frameWidths.upperBound)
        }
    }

    private var dropOverlay: some View {
        RoundedRectangle(cornerRadius: 18)
            .strokeBorder(Theme.ember, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
            .background(RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.45)))
            .overlay {
                Label("Drop to preview looks on this photo", systemImage: "photo.on.rectangle.angled")
                    .font(.title3.weight(.semibold))
            }
            .shadow(color: Theme.ember.opacity(0.4), radius: 20)
            .padding(16)
            .allowsHitTesting(false)
    }
}
