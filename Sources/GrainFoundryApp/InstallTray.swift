import SwiftUI

/// Bottom bar: what will be installed, strength and the Install action, then progress and the result of the last install.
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
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(minHeight: 64)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var selectionSummary: Text {
        let looks = model.selectedLooks.count, bases = model.selectedBaseProfiles.map(\.variant)
        if looks == 0 { return Text("Click film frames to choose looks.") }
        if bases.isEmpty { return Text("Choose a Capture One profile to build on.") }
        let looksText = Text("\(looks) \(looks == 1 ? "look" : "looks")").fontWeight(.semibold)
        return Text("\(looksText) on \(ListFormatter.localizedString(byJoining: bases))")
    }

    @ViewBuilder private var choices: some View {
        selectMenu
        selectionSummary
            .foregroundStyle(model.plannedCount == 0 ? .secondary : .primary)
            .lineLimit(1)
        Spacer(minLength: 12)
        HStack(spacing: 10) {
            Text("Strength").foregroundStyle(.secondary).fixedSize()
            Slider(value: $model.strengthPercent, in: 0...100).frame(width: 160)
                .accessibilityValue("\(Int(model.strengthPercent)) percent")
            Text("\(Int(model.strengthPercent))%").monospacedDigit().frame(width: 40, alignment: .trailing)
        }
        .help("How much of the film look to apply. Previews update as you drag.")
        Button(model.plannedCount == 1 ? "Install 1 Profile" : "Install \(model.plannedCount) Profiles") { model.install() }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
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
                .font(.title2)
                .foregroundStyle(run.failures.isEmpty ? .green : .yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text("Installed \(run.installed.count) of \(run.total) profiles for \(run.cameraModel)").fontWeight(.medium)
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
            Button("Done") { model.dismissRun() }.keyboardShortcut(.defaultAction)
        } else {
            ProgressView(value: Double(run.completed), total: Double(max(run.total, 1))).frame(maxWidth: 320)
            VStack(alignment: .leading, spacing: 1) {
                Text("Installing \(run.completed) of \(run.total) for \(run.cameraModel)").monospacedDigit()
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(remainingText(run)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer()
            Button("Stop") { model.cancelInstall() }.keyboardShortcut(.cancelAction)
        }
    }

    private func remainingText(_ run: InstallRun) -> String {
        guard let seconds = run.secondsRemaining else { return "Estimating time left…" }
        if seconds < 60 { return "Less than a minute left" }
        return "About \(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide))) left"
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
