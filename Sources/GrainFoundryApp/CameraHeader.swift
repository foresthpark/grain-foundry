import GrainFoundryCore
import SwiftUI

/// Top of the browser: which camera the looks are built for, and on which of its Capture One profiles.
struct CameraHeader: View {
    let camera: Camera
    @Bindable var model: FoundryModel

    var body: some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text(camera.brand.uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(.secondary)
                Text(camera.model)
                    .font(Theme.cameraModelFont)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 16)
            VStack(alignment: .trailing, spacing: 6) {
                Text("Build on")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(model.bases, id: \.name) { base in
                        BaseProfileToggle(title: base.variant.isEmpty ? base.name : base.variant, isOn: binding(for: base.name))
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    private func binding(for name: String) -> Binding<Bool> {
        Binding {
            model.selectedBases.contains(name)
        } set: { isOn in
            if isOn { model.selectedBases.insert(name) } else { model.selectedBases.remove(name) }
        }
    }
}

/// A Capture One base profile the looks can be built on; several can be on at once.
private struct BaseProfileToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label(title, systemImage: isOn ? "checkmark" : "plus")
        }
        .toggleStyle(.button)
        .buttonStyle(.bordered)
        .tint(isOn ? Theme.ember : nil)
        .help(isOn ? "Looks will be built on Capture One's \(title) profile" : "Also build looks on Capture One's \(title) profile")
    }
}
