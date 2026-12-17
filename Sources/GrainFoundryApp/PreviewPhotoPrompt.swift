import SwiftUI

/// Asks for the photo every film look is previewed on. Drops are handled by the browser; this is the visible target.
struct PreviewPhotoPrompt: View {
    let model: FoundryModel
    let isDropTargeted: Bool
    let choosePhoto: () -> Void

    private var notice: String? {
        if let error = model.previewError { return error }
        return model.isPreviewPhotoMissing ? "Your last preview photo was moved or deleted." : nil
    }

    var body: some View {
        FoundryEmptyState(
            symbol: "photo.on.rectangle.angled", title: "Show the looks on your photo",
            message: "Drop one of your photos here, or choose one. Every film look is previewed on it, so pick something typical of your work: skin, sky, shadows."
        ) {
            VStack(spacing: 12) {
                Button("Choose Photo…", action: choosePhoto).buttonStyle(EmberButtonStyle())
                if let notice {
                    Label(notice, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.yellow)
                }
            }
        }
        .frame(minHeight: 420)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.ember.opacity(isDropTargeted ? 0.08 : 0.02))
                .strokeBorder(isDropTargeted ? Theme.ember : Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
                .shadow(color: Theme.ember.opacity(isDropTargeted ? 0.45 : 0), radius: 22)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
        .animation(.easeOut(duration: 0.18), value: isDropTargeted)
    }
}
