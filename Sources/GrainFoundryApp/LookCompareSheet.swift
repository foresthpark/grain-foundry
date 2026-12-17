import SwiftUI

/// A large before/after view of one film stock: drag the divider, try its versions and the strength, then add it.
struct LookCompareSheet: View {
    let stock: FilmStock
    @Bindable var model: FoundryModel
    @Environment(\.dismiss) private var dismiss
    @State private var variant: LookVariant
    @State private var graded: CGImage?
    @State private var split = 0.5

    init(stock: FilmStock, model: FoundryModel) {
        self.stock = stock
        self.model = model
        _variant = State(initialValue: stock.variants.first { model.selectedLooks.contains($0.url) } ?? stock.standard)
    }

    private var isSelected: Bool { model.selectedLooks.contains(variant.url) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(stock.brand.uppercased()).font(.caption.weight(.semibold)).tracking(1.5).foregroundStyle(.secondary)
                Text(stock.name).font(.title2.weight(.bold))
                Spacer()
                Text("Drag to compare").font(.callout).foregroundStyle(.secondary)
            }
            comparison
            controls
        }
        .padding(24)
        .frame(minWidth: 860, idealWidth: 1040, minHeight: 640)
        .background(Theme.canvas)
        .task(id: variant) {
            graded = nil
            graded = try? await model.previews.preview(of: variant.url, size: .compare)
        }
    }

    private var comparison: some View {
        GeometryReader { geometry in
            let dividerX = geometry.size.width * split
            ZStack(alignment: .topLeading) {
                if let original = model.ungradedPreviews[.compare] {
                    Image(decorative: original, scale: 1).resizable()
                }
                if let graded {
                    Image(decorative: graded, scale: 1).resizable()
                        .opacity(model.strengthPercent / 100)
                        .mask(alignment: .leading) { Rectangle().frame(width: dividerX) }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Rectangle().fill(.white).frame(width: 2).offset(x: dividerX - 1).shadow(radius: 2)
                CompareLabel(text: "Film look").padding(12)
                CompareLabel(text: "Capture One profile").padding(12).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { split = min(max($0.location.x / geometry.size.width, 0), 1) })
            .accessibilityElement()
            .accessibilityLabel("Before and after comparison")
            .accessibilityValue("\(Int(split * 100)) percent film look")
            .accessibilityAdjustableAction { direction in
                split = min(max(split + (direction == .increment ? 0.1 : -0.1), 0), 1)
            }
        }
        .aspectRatio(3 / 2, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var controls: some View {
        HStack(spacing: 20) {
            if stock.variants.count > 1 {
                Picker("Version", selection: $variant) {
                    ForEach(stock.variants) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            HStack(spacing: 10) {
                Text("Strength").foregroundStyle(.secondary).fixedSize()
                Slider(value: $model.strengthPercent, in: 0...100).frame(width: 160)
                Text("\(Int(model.strengthPercent))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            }
            Spacer()
            Button(isSelected ? "Remove" : "Add to Install") { model.toggle(variant) }
                .fixedSize()
                .tint(isSelected ? nil : Theme.ember)
                .buttonStyle(.borderedProminent)
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
    }
}

private struct CompareLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.55), in: Capsule())
            .foregroundStyle(.white)
    }
}
