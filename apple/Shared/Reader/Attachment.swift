import ClassApp
import Foundation
import TriageKit

/// A file that is attached to a message.
struct Attachment: Hashable, Identifiable {
    var id: Int
    var file: RemoteFile
    var isImage: Bool
    /// In bytes, or 0 when it is unknown.
    var size: Int

    init?(_ media: Media, owner: FileOwner) {
        guard let url = media.displayURI.flatMap(URL.init(string:)) else { return nil }
        id = media.id
        let name = media.filename.flatMap { $0.isEmpty ? nil : $0 } ?? url.lastPathComponent
        file = RemoteFile(url: url, name: name, owner: owner)
        isImage = media.type == "IMAGE"
        size = media.size
    }
}
