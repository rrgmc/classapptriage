import ClassApp
import Foundation
import TriageKit

/// How a message is shared.
enum ShareForm: CaseIterable {
    case text, picture, pdf, attachments
}

/// Something that is ready for other apps.
struct Shareable {
    /// Such as the subject of an email.
    var title: String
    var text: String?
    var files: [URL] = []

    var items: [Any] { text.map { [$0] } ?? files }
}

enum SharingProblem: Error {
    /// A file is not on this device and could not be loaded.
    case filesNotLoaded
    /// The message itself could not be loaded.
    case messageNotLoaded
}

/// What to say when sharing did not work.
struct SharingFailure {
    var title: String
    var message: String

    init(_ error: any Error) {
        switch error {
        case SharingProblem.filesNotLoaded:
            title = String(localized: .Sharing.filesFailed)
            message = String(localized: .Sharing.needsConnection)
        case SharingProblem.messageNotLoaded:
            title = String(localized: .Reader.unavailable)
            message = String(localized: .Sharing.openFirst)
        default:
            title = String(localized: .Sharing.failed)
            message = error.localizedDescription
        }
    }
}

extension ListedMessage {
    var attachmentCount: Int { message.imagesCount + message.videosCount + message.audiosCount + message.filesCount }
}

extension ShareForm {
    func title(for message: ListedMessage?) -> LocalizedStringResource {
        switch self {
        case .text: .Sharing.asText
        case .picture: .Sharing.asImage
        case .pdf: .Sharing.asPDF
        case .attachments:
            message.map { $0.attachmentCount > 0 ? .Sharing.attachmentsOnlyCount(count: $0.attachmentCount) : .Sharing.attachmentsOnly }
                ?? .Sharing.attachmentsOnly
        }
    }
}

/// Prepares messages and moments for other apps, for PDF files and for paper.
///
/// Nothing here contains the recipients of a message: see ``SharedMessage``.
protocol SharePreparing {
    var services: TriageServices { get }
}

extension SharePreparing {
    /// The parts of a message that can be shared. A message that was never opened is not loaded here,
    /// because nobody knows whether that marks it as read.
    func content(of message: ListedMessage) async throws -> (message: SharedMessage, detail: MessageDetail) {
        guard let detail = try? await services.store.detail(of: message.key) else { throw SharingProblem.messageNotLoaded }
        let shared = SharedMessage(
            detail, body: MessageBody(parsing: detail.body), unsupported: UnsupportedContent.of(message.message))
        return (shared, detail)
    }

    func document(of message: ListedMessage) async throws -> MessageDocument {
        await MessageDocument.load(try await content(of: message).message, key: message.key, files: services.files)
    }

    /// One picture for each page.
    func preparePictures(of document: MessageDocument) async throws -> Shareable {
        let pictures = MessagePages(document, format: .picture).pictures()
        let files = pictures.enumerated().map { index, data in
            (document.fileName + (pictures.count > 1 ? " \(index + 1)" : "") + ".jpg", data)
        }
        return Shareable(title: document.message.title, files: try await services.sharedFiles.write(files))
    }

    func preparePDF(of document: MessageDocument) async throws -> Shareable {
        let file = (document.fileName + ".pdf", MessagePages(document, format: .pdf).pdf())
        return Shareable(title: document.message.title, files: try await services.sharedFiles.write([file]))
    }

    func prepareText(of message: ListedMessage) async throws -> Shareable {
        let content = try await content(of: message).message
        return Shareable(title: content.title, text: content.plainText(.app))
    }

    func prepareAttachments(of message: ListedMessage) async throws -> Shareable {
        let (content, detail) = try await content(of: message)
        let files = detail.medias.compactMap { Attachment($0, owner: .message(message.key))?.file }
        return try await prepare(files, title: content.title)
    }

    /// Photos and videos of a moment, without its caption.
    func prepare(_ files: [RemoteFile], title: String) async throws -> Shareable {
        do {
            return Shareable(title: title, files: try await services.sharedFiles.copy(files))
        } catch {
            throw SharingProblem.filesNotLoaded
        }
    }
}
