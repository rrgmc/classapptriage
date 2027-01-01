import SwiftUI
import TriageKit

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
