import ClassApp
import Foundation
import UniformTypeIdentifiers

/// A photo or a video of a moment, with its files.
public struct MomentFile: Hashable, Sendable, Identifiable {
    public var id: Int
    public var isVideo: Bool
    /// The photo or the video itself.
    public var file: RemoteFile
    /// A small picture of it. A video can lack one.
    public var thumbnail: RemoteFile?
    /// The width divided by the height, or nil when it is unknown.
    public var aspectRatio: Double?

    init?(_ media: MomentMedia, position: Int, owner: FileOwner) {
        guard let url = media.displayURI.flatMap(URL.init(string:)) else { return nil }
        id = media.id
        isVideo = media.isVideo
        let ending = media.mimetype.flatMap { UTType(mimeType: $0)?.preferredFilenameExtension }
        let name = SafeFileName.file(
            media.origName, fallback: "\(isVideo ? "Video" : "Photo") \(position + 1)", ending: ending)
        file = RemoteFile(url: url, name: name, owner: owner)
        // The plain address of a photo is a small version of it.
        let small = [media.thumbnail, isVideo ? nil : media.uri].compactMap(\.self).first { !$0.isEmpty }
        thumbnail = small.flatMap(URL.init(string:)).map { RemoteFile(url: $0, name: "thumbnail", owner: owner) }
        aspectRatio = media.width > 0 && media.height > 0 ? Double(media.width) / Double(media.height) : nil
    }
}

extension Moment {
    /// The photos and videos that can be shown.
    public func files(inboxID: Int) -> [MomentFile] {
        let owner = FileOwner.moment(id, inboxID: inboxID)
        return medias.enumerated().compactMap { MomentFile($1, position: $0, owner: owner) }
    }
}
