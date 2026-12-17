import SwiftUI

/// One film stock as a browser cell: the preview graded through the look, its name, and its versions.
struct FilmStockCard: View {
    let stock: FilmStock
    let model: FoundryModel
    let compare: () -> Void
    @State private var graded: CGImage?
    @State private var isHovered = false

    private var isSelected: Bool { model.isSelected(stock) }
    private var isInstalled: Bool { stock.variants.contains(where: model.isInstalled) }
    /// The preview follows the version the user picked, else the normal one.
    private var shownVariant: LookVariant { stock.variants.first { model.selectedLooks.contains($0.url) } ?? stock.standard }
    private var previewKey: String {
        "\(shownVariant.url.path)|\(model.ungradedPreview.map { ObjectIdentifier($0).hashValue } ?? 0)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { model.toggle(stock) } label: { cell }
                .buttonStyle(.plain)
                .overlay(alignment: .topLeading) { if isHovered { compareButton } }
                .onHover { isHovered = $0 }
                .contextMenu {
                    Button(isSelected ? "Remove from Install" : "Add to Install") { model.toggle(stock) }
                    Button("Compare Before and After…", action: compare)
                    Divider()
                    Button("Show Look File in Finder") { model.revealInFinder([shownVariant.url]) }
                }
                .accessibilityLabel("\(stock.brand) \(stock.name)")
                .accessibilityValue(isInstalled ? "Installed" : "")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            if stock.variants.count > 1 {
                HStack(spacing: 4) {
                    ForEach(stock.variants) { VariantToggle(variant: $0, model: model) }
                }
            }
        }
        .task(id: previewKey) {
            graded = nil
            graded = try? await model.previews.preview(of: shownVariant.url)
        }
    }

    private var compareButton: some View {
        Button(action: compare) {
            Image(systemName: "rectangle.split.2x1")
                .padding(6)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .padding(13)
        .help("Compare before and after, larger")
        .accessibilityLabel("Compare \(stock.name) before and after")
    }

    private var cell: some View {
        VStack(alignment: .leading, spacing: 8) {
            preview
                .aspectRatio(3 / 2, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                // Photos-style selection: an ember ring standing just off the image, and a check in the corner.
                .padding(3)
                .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(isSelected ? Theme.ember : .clear, lineWidth: 2.5) }
                .overlay(alignment: .bottomTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Theme.ember)
                            .padding(10)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .shadow(color: .black.opacity(isHovered ? 0.45 : 0.25), radius: isHovered ? 14 : 6, y: isHovered ? 6 : 3)
                .offset(y: isHovered ? -2 : 0)
            HStack(spacing: 6) {
                Text(stock.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                if isInstalled {
                    Label("Installed", systemImage: "checkmark.seal.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.green)
                        .help("Installed in Capture One")
                }
            }
            .padding(.horizontal, 5)
        }
        .contentShape(Rectangle())
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isSelected)
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }

    @ViewBuilder private var preview: some View {
        if let graded, let ungraded = model.ungradedPreview {
            // Blending the graded image over the original matches how strength mixes the look in the profile.
            ZStack {
                Image(decorative: ungraded, scale: 1).resizable()
                Image(decorative: graded, scale: 1).resizable().opacity(model.strengthPercent / 100)
            }
        } else {
            Color.white.opacity(0.05).overlay { ProgressView().controlSize(.small) }
        }
    }
}

/// One version of a stock (−, normal, +…). Several can be installed side by side.
private struct VariantToggle: View {
    let variant: LookVariant
    let model: FoundryModel

    private var isOn: Bool { model.selectedLooks.contains(variant.url) }

    var body: some View {
        Toggle(variant.label, isOn: Binding { isOn } set: { _ in model.toggle(variant) })
            .toggleStyle(.button)
            .controlSize(.small)
            .help(model.isInstalled(variant) ? "\(variant.fileName), installed" : variant.fileName)
    }
}
