import ClassApp
import CoreGraphics
import Foundation
import TriageKit

/// A message with its pictures, ready to be laid out on pages.
nonisolated struct MessageDocument {
    var message: SharedMessage
    /// The pictures inside the text.
    var pictures: [URL: CGImage] = [:]
    /// The attached images.
    var images: [CGImage] = []
    /// Whether a picture could not be loaded.
    var lacksImages = false

    /// Loads the pictures, from this device when they were seen before.
    @MainActor static func load(_ message: SharedMessage, key: MessageKey, files: FileCache) async -> MessageDocument {
        let owner = FileOwner.message(key)
        var document = MessageDocument(message: message)
        func image(_ file: RemoteFile) async -> CGImage? {
            guard let url = try? await files.url(of: file), let image = await PictureDecoder.decode(url) else {
                document.lacksImages = true
                return nil
            }
            return image
        }
        for case .picture(let picture) in message.body.parts where document.pictures[picture.url] == nil {
            document.pictures[picture.url] = await image(picture.file(of: owner))
        }
        for media in message.images {
            guard let attachment = Attachment(media, owner: owner), let image = await image(attachment.file) else { continue }
            document.images.append(image)
        }
        return document
    }

    /// A name for files and print jobs, without an ending.
    var fileName: String {
        let title = SafeFileName.title(message.title)
        return title.isEmpty ? "ClassApp" : title
    }
}

extension SharedMessage.Words {
    static let app: SharedMessage.Words = {
        let parts = Dictionary(
            uniqueKeysWithValues: UnsupportedContent.allCases.map {
                ($0, String(localized: MissingPart.known($0).title))
            })
        return SharedMessage.Words(
            date: { $0.formatted(date: .abbreviated, time: .shortened) },
            attachments: { String(localized: .Printing.attachments(names: $0)) },
            notIncluded: { String(localized: .Printing.notIncluded(parts: $0)) }, part: { parts[$0] ?? "" },
            images: String(localized: .Messages.iconImages), unknownPart: String(localized: .Reader.unknownPart))
    }()
}
