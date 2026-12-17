import SwiftUI

/// Floating panel over the contact sheet: what will be installed, strength and Install; then progress and the result.
struct InstallTray: View {
    @Bindable var model: FoundryModel
    /// The looks on screen now (the current film type, or search results), for Select All.
    let visibleStocks: [FilmStock]
    let visibleScope: String
    @State private var isShowingFailures = false

    var body: some View {
        HStack(spacing: 18) {
            if let run = model.run { runStatus(run) } else { choices }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.09), lineWidth: 1) }
        .shadow(color: .black.opacity(0.5), radius: 28, y: 12)
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: model.run?.isFinished)
    }

    private var selectedLooks: [URL] { model.stocks.flatMap(\.variants).map(\.url).filter(model.selectedLooks.contains) }

    private var selectionSummary: Text {
        let looks = model.selectedLooks.count, bases = model.selectedBaseProfiles.map(\.variant)
        if looks == 0 { return Text("Click film frames to choose looks") }
        if bases.isEmpty { return Text("Choose a Capture One profile to build on") }
        let looksText = Text("\(looks) \(looks == 1 ? "look" : "looks")").fontWeight(.bold)
        return Text("\(looksText) on \(ListFormatter.localizedString(byJoining: bases))")
    }

    @ViewBuilder private var choices: some View {
        selectMenu
        if !selectedLooks.isEmpty { SelectedLooksStrip(looks: selectedLooks, model: model) }
        selectionSummary
            .foregroundStyle(model.plannedCount == 0 ? .secondary : .primary)
            .lineLimit(1)
        Spacer(minLength: 12)
        HStack(spacing: 10) {
            Eyebrow(text: "Strength")
            Slider(value: $model.strengthPercent, in: 0...100).frame(width: 150)
                .accessibilityValue("\(Int(model.strengthPercent)) percent")
            Text("\(Int(model.strengthPercent))%")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(width: 44, alignment: .trailing)
        }
        .help("How much of the film look to apply. Previews update as you drag.")
        Button(model.plannedCount == 1 ? "Install 1 Profile" : "Install \(model.plannedCount) Profiles") { model.install() }
            .buttonStyle(EmberButtonStyle())
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(model.plannedCount == 0)
            .help("Builds each profile and puts it where Capture One finds it (⌘↩)")
    }

    private var selectMenu: some View {
        Menu {
            Button("All \(visibleScope) Looks, Every Version (\(model.versionCount(of: visibleStocks)))") { model.selectAll(visibleStocks) }
            Button("All \(visibleScope) Looks, Normal Version Only (\(visibleStocks.count))") {
                model.selectAll(visibleStocks, normalVersionsOnly: true)
            }
            Divider()
            Button("Every Look in the Library (\(model.versionCount(of: model.stocks)))") { model.selectAll(model.stocks) }
            Divider()
            Button("Clear Selection") { model.selectedLooks = [] }.disabled(model.selectedLooks.isEmpty)
        } label: {
            Text("Select All")
        } primaryAction: {
            model.selectAll(visibleStocks)
        }
        .fixedSize()
        .help("Select every \(visibleScope) look, or open the menu for more choices")
    }

    @ViewBuilder private func runStatus(_ run: InstallRun) -> some View {
        if run.isFinished {
            Image(systemName: run.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 26))
                .foregroundStyle(run.failures.isEmpty ? Theme.ember : .yellow)
                .shadow(color: Theme.ember.opacity(run.failures.isEmpty ? 0.6 : 0), radius: 8)
                .transition(.scale.combined(with: .opacity))
            VStack(alignment: .leading, spacing: 2) {
                Text("Installed \(run.installed.count) of \(run.total) profiles for \(run.cameraModel)").fontWeight(.semibold)
                Text("They're in Capture One's ICC profile list. Restart Capture One if they don't appear.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if !run.failures.isEmpty {
                Button("\(run.failures.count) Failed…") { isShowingFailures = true }
                    .popover(isPresented: $isShowingFailures) { FailureList(failures: run.failures) }
            }
            if !run.installed.isEmpty {
                Button("Show in Finder") { model.revealInFinder(run.installed) }
            }
            Button("Done") { model.dismissRun() }
                .buttonStyle(EmberButtonStyle())
                .keyboardShortcut(.defaultAction)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Developing \(run.cameraModel) profiles").fontWeight(.semibold)
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text("\(run.completed) of \(run.total) · \(remainingText(run))")
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                FilmProgressStrip(fraction: Double(run.completed) / Double(max(run.total, 1)))
            }
            Button("Stop") { model.cancelInstall() }.keyboardShortcut(.cancelAction)
        }
    }

    private func remainingText(_ run: InstallRun) -> String {
        guard let seconds = run.secondsRemaining else { return "estimating time" }
        if seconds < 60 { return "under a minute left" }
        return "about \(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide))) left"
    }
}

/// The picked looks as tiny overlapping frames, so the tray shows what will be installed, not only a count.
private struct SelectedLooksStrip: View {
    let looks: [URL]
    let model: FoundryModel
    private let shownCount = 5

    var body: some View {
        HStack(spacing: -14) {
            ForEach(Array(looks.prefix(shownCount).enumerated()), id: \.element) { index, look in
                LookThumbnail(look: look, model: model)
                    .zIndex(Double(shownCount - index))
            }
        }
        .padding(.trailing, looks.count > shownCount ? 0 : 4)
        .overlay(alignment: .trailing) {
            if looks.count > shownCount {
                Text("+\(looks.count - shownCount)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Capsule().fill(Theme.ember))
                    .foregroundStyle(.white)
                    .offset(x: 14)
            }
        }
        .padding(.trailing, looks.count > shownCount ? 14 : 0)
        .accessibilityHidden(true)
    }
}

private struct LookThumbnail: View {
    let look: URL
    let model: FoundryModel
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: 1).resizable() } else { Theme.filmBase }
        }
        .frame(width: 42, height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .padding(2)
        .background(Theme.filmBase, in: RoundedRectangle(cornerRadius: 4))
        .shadow(color: .black.opacity(0.5), radius: 3, x: 2)
        .task(id: look) { image = try? await model.previews.preview(of: look) }
    }
}

/// Install progress as a strip of film lighting up from left to right.
private struct FilmProgressStrip: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Theme.filmBase
                Rectangle()
                    .fill(Theme.emberGradient)
                    .frame(width: geometry.size.width * fraction)
                    .shadow(color: Theme.ember.opacity(0.8), radius: 8)
                    .animation(.easeOut(duration: 0.4), value: fraction)
                VStack(spacing: 0) {
                    SprocketRow(hole: CGSize(width: 4, height: 2.5), pitch: 8, color: .black.opacity(0.55)).frame(height: 5)
                    Spacer()
                    SprocketRow(hole: CGSize(width: 4, height: 2.5), pitch: 8, color: .black.opacity(0.55)).frame(height: 5)
                }
            }
        }
        .frame(height: 16)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityElement()
        .accessibilityLabel("Install progress")
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

private struct FailureList: View {
    let failures: [(name: String, reason: String)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(failures.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failures[index].name).fontWeight(.medium)
                        Text(failures[index].reason).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 420, height: min(320, Double(failures.count) * 64 + 32))
    }
}
