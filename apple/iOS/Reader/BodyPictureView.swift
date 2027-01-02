import SwiftUI
import TriageKit

/// A picture inside the text of a message. It is as wide as the text allows, but as on the web, not larger than
/// one point per pixel. A tap opens its link or, without one, shows it on the whole screen.
struct BodyPictureView: View {
    let preview: FilePreview
    let picture: BodyPicture
    let owner: FileOwner
    @Environment(\.openURL) private var openURL

    var body: some View {
        let file = picture.file(of: owner)
        FilePicture(file: file) { image, size in
            Button {
                if let link = picture.link { openURL(link) } else { preview.open(file) }
            } label: {
                image.resizable().scaledToFit()
            }
            .buttonStyle(.plain)
            .contextMenu {
                if let link = picture.link { Button(.Reader.openLink, systemImage: "safari") { openURL(link) } }
                Button(.Reader.quickLook, systemImage: "eye") { preview.open(file) }
            }
            .accessibilityLabel(Text(verbatim: picture.description ?? String(localized: .Reader.picture)))
            .accessibilityRemoveTraits(picture.link == nil ? [] : .isButton)
            .accessibilityAddTraits(picture.link == nil ? .isImage : [.isImage, .isLink])
            .frame(maxWidth: size.width)
        } placeholder: { state in
            PicturePlaceholder(state: state)
        }
    }
}
