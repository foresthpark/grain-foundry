import SwiftUI

/// One film stock drawn as a frame of 35 mm negative: the preview graded through the look, with the stock's name as edge print.
struct FilmStockCard: View {
    let stock: FilmStock
    let model: FoundryModel
    let compare: () -> Void
    @State private var graded: CGImage?
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSelected: Bool { model.isSelected(stock) }
    private var isInstalled: Bool { stock.variants.contains(where: model.isInstalled) }
    /// The preview follows the version the user picked, else the normal one.
    private var shownVariant: LookVariant { stock.variants.first { model.selectedLooks.contains($0.url) } ?? stock.standard }
    private var previewKey: String {
        "\(shownVariant.url.path)|\(model.ungradedPreview.map { ObjectIdentifier($0).hashValue } ?? 0)"
    }
    private var outlineColor: Color {
        if isSelected { return Theme.ember }
        return isHovered ? .white.opacity(0.22) : .white.opacity(0.04)
    }
    /// Edge print names the version when it isn't the normal one: "PORTRA 400 ▸ +".
    private var edgePrintName: String {
        let name = stock.name.uppercased()
        return stock.variants.count > 1 && shownVariant.label != "Normal" ? "\(name) ▸ \(shownVariant.label)" : name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { model.toggle(stock) } label: { negativeFrame }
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
                HStack(spacing: 5) {
                    ForEach(stock.variants) { VariantChip(variant: $0, model: model) }
                }
                .padding(.leading, 2)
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
                .font(.callout.weight(.semibold))
                .padding(7)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .padding(.top, 22)
        .padding(.leading, 16)
        .help("Compare before and after, larger")
        .accessibilityLabel("Compare \(stock.name) before and after")
    }

    private var negativeFrame: some View {
        VStack(spacing: 0) {
            SprocketRow().frame(height: 16)
            preview
                .aspectRatio(3 / 2, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .padding(.horizontal, 10)
            SprocketRow().frame(height: 16)
            HStack(spacing: 8) {
                Text(edgePrintName).lineLimit(1)
                Spacer(minLength: 0)
                if isInstalled { Text("● INSTALLED").opacity(0.75) }
            }
            .font(Theme.edgePrintFont)
            .tracking(0.8)
            .foregroundStyle(Theme.edgePrint)
            .padding(.horizontal, 12)
            .padding(.bottom, 9)
        }
        .background(Theme.filmBase, in: RoundedRectangle(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(outlineColor, lineWidth: isSelected ? 2 : 1) }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Theme.ember)
                    .shadow(color: Theme.ember.opacity(0.8), radius: 6)
                    .offset(x: 8, y: -8)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        // Halation: a selected frame glows like light blooming through an overexposed negative, as in the app icon.
        .shadow(color: isSelected ? Theme.ember.opacity(0.55) : .black.opacity(isHovered ? 0.55 : 0.35),
                radius: isSelected ? 18 : (isHovered ? 16 : 8), y: isSelected ? 0 : (isHovered ? 8 : 4))
        .scaleEffect(isHovered && !reduceMotion ? 1.015 : 1)
        .contentShape(Rectangle())
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isSelected)
        .animation(.easeOut(duration: 0.18), value: isHovered)
    }

    @ViewBuilder private var preview: some View {
        if let graded, let ungraded = model.ungradedPreview {
            // Blending the graded image over the original matches how strength mixes the look in the profile.
            ZStack {
                Image(decorative: ungraded, scale: 1).resizable()
                Image(decorative: graded, scale: 1).resizable().opacity(model.strengthPercent / 100)
            }
        } else {
            Color.black.overlay { ProgressView().controlSize(.small) }
        }
    }
}

/// One version of a stock (−, normal, +…). Several can be installed side by side.
private struct VariantChip: View {
    let variant: LookVariant
    let model: FoundryModel

    private var isOn: Bool { model.selectedLooks.contains(variant.url) }

    var body: some View {
        Toggle(isOn: Binding { isOn } set: { _ in model.toggle(variant) }) {
            HStack(spacing: 4) {
                Text(variant.label)
                if model.isInstalled(variant) { Circle().fill(Theme.edgePrint).frame(width: 4, height: 4) }
            }
        }
        .toggleStyle(ChipToggleStyle(isCompact: true))
        .help(model.isInstalled(variant) ? "\(variant.fileName) · installed" : variant.fileName)
    }
}
