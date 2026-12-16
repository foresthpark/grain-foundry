import SwiftUI

/// Detail column: which base profiles, how strong, then generate and install.
struct GeneratePanel: View {
    @Bindable var model: FoundryModel

    private var canGenerate: Bool { model.plannedJobCount > 0 && !model.isGenerating }

    var body: some View {
        if model.selectedCamera == nil {
            ContentUnavailableView("Pick a camera", systemImage: "camera.aperture",
                                   description: Text("Choose your camera in the sidebar, then tick the looks to bake in."))
        } else {
            Form {
                Section("Base profiles") {
                    ForEach(model.variants, id: \.name) { base in
                        Toggle(base.variant.isEmpty ? base.name : base.variant, isOn: variantBinding(base.name))
                    }
                }
                Section("Strength") {
                    HStack {
                        Slider(value: $model.strengthPercent, in: 0...100, step: 5)
                        Text("\(Int(model.strengthPercent))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Section {
                    generateControls
                } footer: {
                    Text("Profiles install to ~/Library/ColorSync/Profiles. Restart Capture One if new ones don't appear.")
                }
                if !model.results.isEmpty {
                    Section("Results") {
                        ForEach(model.results) { GeneratedProfileRow(profile: $0, model: model) }
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    @ViewBuilder private var generateControls: some View {
        HStack {
            Button("Generate \(model.plannedJobCount) Profiles") { model.generate() }
                .keyboardShortcut(.defaultAction)
                .disabled(!canGenerate)
            if model.isGenerating {
                ProgressView(value: Double(model.completedJobs), total: Double(max(model.totalJobs, 1)))
                Button("Cancel") { model.cancel() }
            }
        }
    }

    private func variantBinding(_ name: String) -> Binding<Bool> {
        Binding {
            model.selectedVariants.contains(name)
        } set: { isOn in
            if isOn { model.selectedVariants.insert(name) } else { model.selectedVariants.remove(name) }
        }
    }
}

private struct GeneratedProfileRow: View {
    let profile: GeneratedProfile
    let model: FoundryModel

    var body: some View {
        switch profile.outcome {
        case .success(let url):
            HStack {
                Label(profile.name, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Spacer()
                Button("Show in Finder") { model.revealInFinder(url) }.buttonStyle(.link)
            }
        case .failure(let error):
            Label("\(profile.name): \(error)", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
        }
    }
}
