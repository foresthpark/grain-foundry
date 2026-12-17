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
            .background(Theme.canvas)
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
                ContentUnavailableView {
                    Label("Add your film looks", systemImage: "film.stack")
                } description: {
                    Text("Grain Foundry uses film looks saved as Hald CLUT images, such as the RawTherapee film simulation collection. Choose the folder they're in.")
                } actions: {
                    Button("Choose Looks Folder…") { isChoosingLooksFolder = true }.buttonStyle(.borderedProminent)
                }
            } else {
                ScrollView {
                    CameraHeader(camera: camera, model: model)
                    ContactSheet(stocks: visibleStocks, groupByCategory: !search.isEmpty, model: model) { comparedStock = $0 }
                }
                .overlay { if visibleStocks.isEmpty && !search.isEmpty { ContentUnavailableView.search(text: search) } }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    InstallTray(model: model, visibleStocks: visibleStocks, visibleScope: search.isEmpty ? categoryTitle(activeCategory) : "Results")
                }
            }
        } else if model.loadError == nil {
            ContentUnavailableView("Choose your camera", systemImage: "camera.aperture",
                                   description: Text("Film looks are built on Capture One's own profile for your camera, so pick it in the sidebar first."))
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
                Section(model.previewPhoto.map { "Showing \($0.lastPathComponent)" } ?? "Showing the color chart") {
                    Button("Preview on My Photo…") { isChoosingPhoto = true }
                    Button("Preview on Color Chart") { Task { await model.usePreview(photo: nil) } }
                        .disabled(model.previewPhoto == nil)
                }
                Divider()
                Button("Change Looks Folder…") { isChoosingLooksFolder = true }
            }
            .help("Choose what the look previews show")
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
}
