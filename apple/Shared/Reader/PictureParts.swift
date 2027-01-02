import SwiftUI
import TriageKit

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
