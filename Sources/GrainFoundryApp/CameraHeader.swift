import GrainFoundryCore
import SwiftUI

/// Top of the browser: which camera the looks are built for, and on which of its Capture One profiles.
struct CameraHeader: View {
    let camera: Camera
    @Bindable var model: FoundryModel

    private var installedCount: Int { model.installedProfiles(for: camera.prefix).count }

    var body: some View {
        HStack(alignment: .bottom, spacing: 32) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle().fill(Theme.ember).frame(width: 6, height: 6).shadow(color: Theme.ember, radius: 4)
                    Eyebrow(text: camera.brand)
                }
                Text(camera.model)
                    .font(Theme.cameraModelFont)
                    .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .shadow(color: Theme.ember.opacity(0.25), radius: 18)
                Text(summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 16)
            VStack(alignment: .trailing, spacing: 8) {
                Eyebrow(text: "Build on")
                HStack(spacing: 6) {
                    ForEach(model.bases, id: \.name) { base in
                        Toggle(base.variant.isEmpty ? base.name : base.variant, isOn: binding(for: base.name))
                            .toggleStyle(ChipToggleStyle())
                            .help("Build looks on Capture One's \(base.variant) profile for this camera")
                    }
                }
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 32)
        .padding(.top, 30)
        .padding(.bottom, 6)
    }

    private var summary: String {
        let looks = "\(model.stocks.count) film stocks"
        return installedCount == 0 ? "\(looks) · none installed yet" : "\(looks) · \(installedCount) profiles installed"
    }

    private func binding(for name: String) -> Binding<Bool> {
        Binding {
            model.selectedBases.contains(name)
        } set: { isOn in
            if isOn { model.selectedBases.insert(name) } else { model.selectedBases.remove(name) }
        }
    }
}
