import SwiftUI

/// First run without film looks: download the free collection in one click, or point at a copy the user already has.
struct LooksSetupPrompt: View {
    let model: FoundryModel
    let chooseFolder: () -> Void
    private var download: LooksDownload { model.looksDownload }
    private var size: String { ByteCountFormatter.string(fromByteCount: LooksDownload.byteCount, countStyle: .file) }

    var body: some View {
        FoundryEmptyState(
            symbol: "film.stack", title: "Get the film looks",
            message: "Grain Foundry uses the free RawTherapee Film Simulation Collection by Pat David, Pavlov Dmitry and Michael Ezra: nearly 300 film looks, \(size), shared under CC BY-SA 4.0."
        ) {
            switch download.phase {
            case .downloading: downloadProgress
            case .installing: ProgressView("Unpacking film looks…").controlSize(.small)
            case .idle, .paused, .failed: choices
            }
        }
    }

    private var choices: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Button(download.phase == .paused ? "Resume Download" : "Download Looks") {
                    download.start { model.openLooksFolder($0) }
                }
                .buttonStyle(.borderedProminent)
                Button("I Already Have Them…", action: chooseFolder)
            }
            .controlSize(.large)
            if case .failed(let reason) = download.phase {
                Label(reason, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            }
        }
    }

    private var downloadProgress: some View {
        VStack(spacing: 10) {
            ProgressView(value: download.fraction).frame(width: 320)
            HStack {
                Text("\(Int(download.fraction * 100))% of \(size)").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button("Pause") { download.pause() }.controlSize(.small)
            }
            .frame(width: 320)
        }
    }
}
