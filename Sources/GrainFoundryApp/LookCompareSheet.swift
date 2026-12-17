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
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            comparison
            controls
        }
        .padding(24)
        .frame(minWidth: 860, idealWidth: 1040, minHeight: 640)
        .background { DarkroomBackground() }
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
                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white))
                    .shadow(color: .black.opacity(0.4), radius: 6)
                    .position(x: dividerX, y: geometry.size.height / 2)
                    .help("Drag to compare")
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
        .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 20) {
            if stock.variants.count > 1 {
                HStack(spacing: 6) {
                    Eyebrow(text: "Version")
                    ForEach(stock.variants) { option in
                        Toggle(option.label, isOn: Binding { variant == option } set: { if $0 { variant = option } })
                            .toggleStyle(ChipToggleStyle())
                    }
                }
            }
            HStack(spacing: 10) {
                Eyebrow(text: "Strength")
                Slider(value: $model.strengthPercent, in: 0...100).frame(width: 160)
                Text("\(Int(model.strengthPercent))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            }
            Spacer()
            if isSelected {
                Button("Remove") { model.toggle(variant) }
            } else {
                Button("Add to Install") { model.toggle(variant) }.buttonStyle(EmberButtonStyle()).fixedSize()
            }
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
