import GrainFoundryCore
import SwiftUI

/// Top of the browser: which camera the looks are built for, and on which of its Capture One profiles.
struct CameraHeader: View {
    let camera: Camera
    @Bindable var model: FoundryModel

    private var installedCount: Int { model.installedProfiles(for: camera.prefix).count }

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                (Text(camera.brand + " ").foregroundStyle(.secondary) + Text(camera.model))
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(1)
                Text(summary).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 16)
            HStack(spacing: 14) {
                Text("Build on").foregroundStyle(.secondary)
                ForEach(model.bases, id: \.name) { base in
                    Toggle(base.variant.isEmpty ? base.name : base.variant, isOn: binding(for: base.name))
                        .toggleStyle(.checkbox)
                        .help("Build looks on Capture One's \(base.variant) profile for this camera")
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 28)
        .padding(.bottom, 4)
    }

    private var summary: String {
        let looks = "\(model.stocks.count) film stocks"
        return installedCount == 0 ? "\(looks), none installed yet" : "\(looks), \(installedCount) profiles installed"
    }

    private func binding(for name: String) -> Binding<Bool> {
        Binding {
            model.selectedBases.contains(name)
        } set: { isOn in
            if isOn { model.selectedBases.insert(name) } else { model.selectedBases.remove(name) }
        }
    }
}
