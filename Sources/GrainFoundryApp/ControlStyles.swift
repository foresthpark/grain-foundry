import SwiftUI

/// The one primary action per screen: lit ember, with the icon's glow.
struct EmberButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isEnabled ? Color.white : Color.secondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background {
                RoundedRectangle(cornerRadius: 9)
                    .fill(isEnabled ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Color.white.opacity(0.07)))
            }
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(isEnabled ? 0.28 : 0.06), lineWidth: 0.5) }
            .shadow(color: Theme.ember.opacity(isEnabled ? (configuration.isPressed ? 0.25 : 0.5) : 0), radius: 12, y: 2)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// An on/off capsule: base profiles and look versions. "On" is a tinted fill with ember text, never a side stripe.
struct ChipToggleStyle: ToggleStyle {
    var isCompact = false

    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            configuration.label
                .lineLimit(1)
                .fixedSize()
                .font(.system(size: isCompact ? 11 : 12.5, weight: isOn ? .bold : .medium))
                .foregroundStyle(isOn ? Theme.ember : Color.secondary)
                .padding(.horizontal, isCompact ? 9 : 13)
                .padding(.vertical, isCompact ? 3.5 : 6)
                .background(Capsule().fill(isOn ? Theme.ember.opacity(0.16) : Color.white.opacity(0.05)))
                .overlay(Capsule().strokeBorder(isOn ? Theme.ember.opacity(0.75) : Color.white.opacity(0.1), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Small uppercase label above a group of controls.
struct Eyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(Theme.eyebrowFont)
            .tracking(2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
    }
}
