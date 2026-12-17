import SwiftUI

/// Grain Foundry's few colors and type styles. Everything else is the system's.
enum Theme {
    /// From the app icon. Only for selection and the main action.
    static let ember = Color(red: 1.0, green: 0.42, blue: 0.10)
    /// Neutral gray surround, as in Capture One, so the UI doesn't tint how a look is judged.
    static let canvas = Color(white: 0.13)
    /// Film base around each frame, and the amber edge print photographers know from negatives.
    static let filmBase = Color(red: 0.06, green: 0.055, blue: 0.05)
    static let sprocket = Color(red: 0.17, green: 0.16, blue: 0.15)
    static let edgePrint = Color(red: 0.95, green: 0.66, blue: 0.23)

    static let edgePrintFont = Font.system(size: 10.5, weight: .semibold, design: .monospaced)
    static let cameraModelFont = Font.system(size: 34, weight: .black).width(.expanded)
}
