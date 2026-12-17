import ImageIO
import SwiftUI

/// Asks for the photo every film look is previewed on. Drops are handled by the browser; this is the visible target.
struct PreviewPhotoPrompt: View {
    let model: FoundryModel
    let isDropTargeted: Bool
    let choosePhoto: () -> Void


    var body: some View {
        FoundryEmptyState(
            symbol: "photo.on.rectangle.angled", title: "Show the looks on your photo",
            message: "Drop one of your photos here, or choose one. Every film look is previewed on it, so pick something typical of your work: skin, sky, shadows."
        ) {
            VStack(spacing: 12) {
                Button("Choose Photo…", action: choosePhoto).buttonStyle(.borderedProminent).controlSize(.large)
                if !model.recentPhotos.isEmpty {
                    Text("Recent photos").font(.headline).foregroundStyle(.secondary).padding(.top, 16)
                    HStack(spacing: 12) {
                        ForEach(model.recentPhotos, id: \.self) { photo in
                            RecentPhotoButton(photo: photo) { Task { await model.usePreview(photo: photo) } }
                        }
                    }
                }
                if let notice = model.previewError {
                    Label(notice, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.yellow)
                }
            }
        }
        .frame(minHeight: 420)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(isDropTargeted ? Theme.ember.opacity(0.08) : Theme.cell)
                .strokeBorder(isDropTargeted ? Theme.ember : Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .animation(.easeOut(duration: 0.18), value: isDropTargeted)
    }
}

/// A thumbnail of a past preview photo; clicking it previews on that photo again.
private struct RecentPhotoButton: View {
    let photo: URL
    let action: () -> Void
    @State private var thumbnail: CGImage?
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Group {
                    if let thumbnail { Image(decorative: thumbnail, scale: 1).resizable().scaledToFill() } else { Color.white.opacity(0.06) }
                }
                .frame(width: 120, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(isHovered ? Theme.ember : Color.white.opacity(0.12), lineWidth: 1.5) }
                Text(photo.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(width: 120)
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(photo.path)
        .task(id: photo) {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 240,
                           kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
            thumbnail = CGImageSourceCreateWithURL(photo as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }
        }
    }
}
