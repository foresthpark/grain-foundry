import SwiftUI

/// Grain Foundry's few colors. The photos carry the color; the interface stays neutral so it doesn't tint how a look is judged.
enum Theme {
    /// From the app icon, used flat: selection, the main action and progress only.
    static let ember = Color(red: 0.93, green: 0.43, blue: 0.16)
    /// Neutral gray surround, as in Capture One.
    static let canvas = Color(white: 0.13)
    /// The cell behind each thumbnail, one step lighter than the canvas, as in Capture One's browser.
    static let cell = Color.white.opacity(0.045)
}
