import AppKit
import ClassApp
import Observation
import TriageKit
import UniformTypeIdentifiers

/// Shares, exports and prints messages and moments, with the menus and the dialogs of the Mac.
@Observable
final class SharingModel: SharePreparing {
    /// Something is being loaded for sharing, exporting or printing.
    private(set) var isWorking = false
    /// The view that the share menu points to.
    @ObservationIgnored weak var anchor: NSView?

    @ObservationIgnored let services: TriageServices
    @ObservationIgnored private var picker: NSSharingServicePicker?
    @ObservationIgnored private var pickerDelegate: PickerDelegate?

    init(services: TriageServices) { self.services = services }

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
        let failure = SharingFailure(error)
        let alert = NSAlert()
        alert.messageText = failure.title
        alert.informativeText = failure.message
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
