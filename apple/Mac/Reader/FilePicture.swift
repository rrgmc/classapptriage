import AppKit
import ImageIO
import SwiftUI
import TriageKit

/// Why a picture is not there.
enum FilePictureState: Equatable {
    case loading
    case failed
}

/// Shows a picture of the server, and keeps it on this device. When the connection comes back, it tries
/// again.
struct FilePicture<Picture: View, Placeholder: View>: View {
    /// Without a file, the placeholder is shown.
    let file: RemoteFile?
    /// A larger picture is made smaller, to save memory.
    var maxPixels = 2560
    /// Gets the picture and its size in pixels.
    @ViewBuilder let picture: (Image, CGSize) -> Picture
    @ViewBuilder let placeholder: (FilePictureState) -> Placeholder

    @Environment(AppModel.self) private var app
    @State private var image: CGImage?
    @State private var state = FilePictureState.loading

    private struct Attempt: Equatable {
        var file: RemoteFile?
        var isOnline: Bool
    }

    var body: some View {
        Group {
            if let image {
                picture(Image(decorative: image, scale: 1), CGSize(width: image.width, height: image.height))
            } else {
                placeholder(state)
            }
        }
        .task(id: Attempt(file: file, isOnline: app.services.sync.isOnline)) { await load() }
    }

    private func load() async {
        guard image == nil, let file else { return }
        state = .loading
        guard let url = try? await app.services.files.url(of: file), let loaded = await PictureDecoder.decode(url, maxPixels: maxPixels)
        else {
            if !Task.isCancelled { state = .failed }
            return
        }
        image = loaded
    }
}

enum PictureDecoder {
    /// Reads a picture away from the main actor. Very large ones are made smaller.
    @concurrent
    static func decode(_ url: URL, maxPixels: Int = 2560) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// A picture inside the text of a message. It is as wide as the text allows, but as on the web, not
/// larger than one point per pixel. A click opens its link.
struct BodyPictureView: View {
    let window: MainWindowModel
    let picture: BodyPicture
    let owner: FileOwner

    var body: some View {
        let file = picture.file(of: owner)
        FilePicture(file: file) { image, size in
            PreviewableFile(file: file, preview: window.preview, link: picture.link) {
                image.resizable()
                    .scaledToFit()
                    .accessibilityLabel(Text(picture.description ?? String(localized: .Reader.picture)))
            }
            .frame(maxWidth: size.width)
        } placeholder: { state in
            PicturePlaceholder(state: state)
        }
    }
}

extension BodyPicture {
    func file(of owner: FileOwner) -> RemoteFile {
        let name = url.scheme == "data" ? "" : url.lastPathComponent
        return RemoteFile(url: url, name: name.isEmpty ? String(localized: .Reader.pictureName) : name, owner: owner)
    }
}

struct PicturePlaceholder: View {
    let state: FilePictureState

    var body: some View {
        switch state {
        case .loading:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 80)
        case .failed:
            Label(.Reader.pictureFailed, systemImage: "photo.badge.exclamationmark")
                .foregroundStyle(.secondary)
        }
    }
}
