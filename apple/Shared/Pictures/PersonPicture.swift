import SwiftUI
import TriageKit

/// The picture of a person or, without one, the initials.
struct PersonPicture: View {
    let name: String
    let picture: RemoteFile?
    var size: CGFloat = 36

    var body: some View {
        FilePicture(file: picture, maxPixels: PictureMemory.maxPixels) { image, _ in
            image.resizable().scaledToFill()
        } placeholder: { _ in
            Text(verbatim: initials(of: name))
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}
