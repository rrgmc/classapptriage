import AppKit
import ClassApp
import Observation
import TriageKit
import UniformTypeIdentifiers

/// How a message is shared.
enum ShareForm: CaseIterable {
    case text, picture, pdf, attachments
}

/// Something that is ready for the share menu of the system.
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

/// Prepares messages and moments for other apps, for PDF files and for paper.
///
/// Nothing here contains the recipients of a message: see ``SharedMessage``.
@Observable
final class SharingModel {
    /// Something is being loaded for sharing, exporting or printing.
    private(set) var isWorking = false
    /// The view that the share menu points to.
    @ObservationIgnored weak var anchor: NSView?

    @ObservationIgnored private let services: TriageServices
    @ObservationIgnored private var picker: NSSharingServicePicker?
    @ObservationIgnored private var pickerDelegate: PickerDelegate?

    init(services: TriageServices) { self.services = services }

    // MARK: - Preparing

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

    // MARK: - Commands

    func share(_ message: ListedMessage, as form: ShareForm) {
        run { [self] in
            switch form {
            case .text: present(try await prepareText(of: message))
            case .attachments: present(try await prepareAttachments(of: message))
            case .picture, .pdf:
                let document = try await document(of: message)
                guard goesOnWithout(document) else { return }
                present(try await form == .pdf ? preparePDF(of: document) : preparePictures(of: document))
            }
        }
    }

    func share(_ files: [RemoteFile], of moment: Moment) {
        run { [self] in present(try await prepare(files, title: moment.entity?.fullname ?? "")) }
    }

    func copyText(of message: ListedMessage, to pasteboard: NSPasteboard = .general) async throws {
        guard let text = try await prepareText(of: message).text else { return }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func copyText(of message: ListedMessage) { run { [self] in try await copyText(of: message, to: .general) } }

    func exportPDF(_ message: ListedMessage) {
        run { [self] in
            let document = try await document(of: message)
            guard goesOnWithout(document) else { return }
            let panel = NSSavePanel()
            panel.nameFieldStringValue = document.fileName + ".pdf"
            panel.allowedContentTypes = [.pdf]
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let destination = panel.url else { return }
            try MessagePages(document, format: .pdf).pdf().write(to: destination)
        }
    }

    func print(_ message: ListedMessage) {
        run { [self] in
            let document = try await document(of: message)
            guard goesOnWithout(document) else { return }
            let operation = MessagePrintView.operation(for: document)
            if let front = frontWindow {
                operation.runModal(for: front, delegate: nil, didRun: nil, contextInfo: nil)
            } else {
                operation.run()
            }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        if isWorking { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do { try await work() } catch { show(error) }
        }
    }

    // MARK: - Windows of the system

    private var frontWindow: NSWindow? { anchor?.window ?? NSApp.mainWindow }

    /// Asks whether to go on when a picture is missing.
    private func goesOnWithout(_ document: MessageDocument) -> Bool {
        guard document.lacksImages else { return true }
        let alert = NSAlert()
        alert.messageText = String(localized: .Sharing.imagesMissingTitle)
        alert.informativeText = String(localized: .Sharing.imagesMissingMessage)
        alert.addButton(withTitle: String(localized: .Sharing.goOnWithout))
        alert.addButton(withTitle: String(localized: .Account.cancel))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func show(_ error: any Error) {
        let alert = NSAlert()
        switch error {
        case SharingProblem.filesNotLoaded:
            alert.messageText = String(localized: .Sharing.filesFailed)
            alert.informativeText = String(localized: .Sharing.needsConnection)
        case SharingProblem.messageNotLoaded:
            alert.messageText = String(localized: .Reader.unavailable)
            alert.informativeText = String(localized: .Sharing.openFirst)
        default:
            alert.messageText = String(localized: .Sharing.failed)
            alert.informativeText = error.localizedDescription
        }
        alert.runModal()
    }

    /// Opens the share menu of the system.
    private func present(_ shareable: Shareable) {
        let picker = NSSharingServicePicker(items: shareable.items)
        let delegate = PickerDelegate(title: shareable.title) { [weak self] in
            self?.picker = nil
            self?.pickerDelegate = nil
        }
        picker.delegate = delegate
        self.picker = picker
        pickerDelegate = delegate
        if let anchor, anchor.window?.isVisible == true, !anchor.visibleRect.isEmpty {
            picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        } else if let content = NSApp.mainWindow?.contentView {
            // The person removed the button from the toolbar.
            let top = NSRect(x: content.bounds.midX, y: content.bounds.maxY - 60, width: 1, height: 1)
            picker.show(relativeTo: top, of: content, preferredEdge: .minY)
        }
    }
}

private final class PickerDelegate: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    private let title: String
    private let onEnd: () -> Void

    init(title: String, onEnd: @escaping () -> Void) {
        self.title = title
        self.onEnd = onEnd
    }

    func sharingServicePicker(
        _ picker: NSSharingServicePicker, delegateFor service: NSSharingService
    ) -> (any NSSharingServiceDelegate)? { self }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        service?.subject = title
        onEnd()
    }
}
