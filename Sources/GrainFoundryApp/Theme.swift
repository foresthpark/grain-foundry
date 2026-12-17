import SwiftUI

/// Grain Foundry's colors and type. The look borrows from the app icon: molten ember light seen through film.
enum Theme {
    /// From the app icon. Only for selection, the main action and progress.
    static let ember = Color(red: 1.0, green: 0.42, blue: 0.10)
    static let emberGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.58, blue: 0.24), ember, Color(red: 0.80, green: 0.24, blue: 0.05)],
        startPoint: .top, endPoint: .bottom)
    /// The deep teal in the icon's corner: a faint counter-light in the header.
    static let teal = Color(red: 0.10, green: 0.36, blue: 0.40)
    /// Neutral gray surround, as in Capture One, so the UI doesn't tint how a look is judged.
    static let canvas = Color(white: 0.12)
    /// Film base around each frame, and the amber edge print photographers know from negatives.
    static let filmBase = Color(red: 0.055, green: 0.05, blue: 0.045)
    static let sprocket = Color(red: 0.17, green: 0.16, blue: 0.15)
    static let edgePrint = Color(red: 0.95, green: 0.66, blue: 0.23)

    static let edgePrintFont = Font.system(size: 10.5, weight: .semibold, design: .monospaced)
    static let cameraModelFont = Font.system(size: 54, weight: .black).width(.expanded)
    static let sectionTitleFont = Font.system(size: 14, weight: .heavy).width(.expanded)
    static let eyebrowFont = Font.system(size: 11, weight: .bold).width(.expanded)
}

/// The window's backdrop: neutral gray, a soft light leak behind the header only, and fine film grain over everything.
struct DarkroomBackground: View {
    var body: some View {
        ZStack {
            Theme.canvas
            RadialGradient(colors: [Theme.ember.opacity(0.17), .clear], center: UnitPoint(x: 0.05, y: -0.08), startRadius: 0, endRadius: 560)
            RadialGradient(colors: [Theme.teal.opacity(0.16), .clear], center: UnitPoint(x: 1.0, y: -0.1), startRadius: 0, endRadius: 460)
            FilmGrain()
        }
        .ignoresSafeArea()
    }
}

/// Static film grain: a tiled noise texture, so it costs nothing per frame.
struct FilmGrain: View {
    var opacity = 0.07

    @MainActor private static let tile: CGImage = {
        let side = 192
        var pixels = [UInt8](repeating: 0, count: side * side)
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        for index in pixels.indices {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            pixels[index] = UInt8(truncatingIfNeeded: state >> 56)
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }()

    var body: some View {
        Image(decorative: Self.tile, scale: 2)
            .resizable(resizingMode: .tile)
            .blendMode(.overlay)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The perforations along each edge of a 35 mm frame, also used on the install progress strip.
struct SprocketRow: View {
    var hole = CGSize(width: 7, height: 5)
    var pitch = 12.0
    var color = Theme.sprocket

    var body: some View {
        Canvas { context, size in
            let count = Int((size.width - 8) / pitch)
            let usedWidth: Double = Double(count) * pitch - pitch + hole.width
            let start: Double = (size.width - usedWidth) / 2
            let top: Double = (size.height - hole.height) / 2
            for index in 0..<count {
                let rect = CGRect(x: start + Double(index) * pitch, y: top, width: hole.width, height: hole.height)
                context.fill(Path(roundedRect: rect, cornerRadius: min(hole.height, hole.width) / 4), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}
