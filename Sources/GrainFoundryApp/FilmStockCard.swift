import SwiftUI

/// One film stock drawn as a frame of 35 mm negative: the preview graded through the look, with the stock's name as edge print.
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
    private var outlineColor: Color {
        if isSelected { return Theme.ember }
        return isHovered ? .white.opacity(0.22) : .clear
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
                HStack(spacing: 4) {
                    ForEach(stock.variants) { VariantChip(variant: $0, model: model) }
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
            SprocketRow()
            preview
                .aspectRatio(3 / 2, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .padding(.horizontal, 10)
            SprocketRow()
            HStack {
                Text(stock.name.uppercased()).lineLimit(1)
                Spacer(minLength: 8)
                if isInstalled { Text("INSTALLED") }
            }
            .font(Theme.edgePrintFont)
            .tracking(0.8)
            .foregroundStyle(Theme.edgePrint)
            .padding(.horizontal, 12)
            .padding(.bottom, 9)
        }
        .background(Theme.filmBase, in: RoundedRectangle(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(outlineColor, lineWidth: 2) }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Theme.ember)
                    .offset(x: 8, y: -8)
            }
        }
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.15), value: isSelected)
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

/// The perforations along each edge of a 35 mm frame.
private struct SprocketRow: View {
    var body: some View {
        Canvas { context, size in
            let hole = CGSize(width: 7, height: 5), pitch = 12.0
            let count = Int((size.width - 8) / pitch)
            let usedWidth: Double = Double(count) * pitch - pitch + hole.width
            let start: Double = (size.width - usedWidth) / 2
            let top: Double = (size.height - hole.height) / 2
            for index in 0..<count {
                let rect = CGRect(x: start + Double(index) * pitch, y: top, width: hole.width, height: hole.height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(Theme.sprocket))
            }
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// One version of a stock (−, normal, +…). Several can be installed side by side.
private struct VariantChip: View {
    let variant: LookVariant
    let model: FoundryModel

    private var isOn: Bool { model.selectedLooks.contains(variant.url) }

    var body: some View {
        Button { model.toggle(variant) } label: {
            HStack(spacing: 3) {
                Text(variant.label)
                if model.isInstalled(variant) { Circle().fill(Theme.edgePrint).frame(width: 4, height: 4) }
            }
        }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(isOn ? Theme.ember : nil)
            .fontWeight(isOn ? .semibold : .regular)
            .help(model.isInstalled(variant) ? "\(variant.fileName) · installed" : variant.fileName)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
