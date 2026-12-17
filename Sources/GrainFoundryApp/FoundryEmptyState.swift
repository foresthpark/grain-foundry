import SwiftUI

/// A full-area prompt for the next step: a glowing symbol, a heading in the app's wide type, and the action to take.
struct FoundryEmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.emberGradient)
                .frame(width: 88, height: 88)
                .background(Circle().fill(Theme.ember.opacity(0.08)))
                .overlay(Circle().strokeBorder(Theme.ember.opacity(0.3), lineWidth: 1))
                .shadow(color: Theme.ember.opacity(0.35), radius: 24)
            Text(title)
                .font(.system(size: 26, weight: .heavy).width(.expanded))
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            actions.padding(.top, 4)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension FoundryEmptyState where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}
