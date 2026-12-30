import AppKit
import ClassApp
import SwiftUI
import TriageKit

extension MainWindowModel {
    /// The message that is shared, exported and printed: the open one, once its content is there.
    var sharedMessage: ListedMessage? { reader.detail == nil ? nil : reader.listed }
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

/// The forms in which a message can be shared, for every menu.
private struct ShareFormItems: View {
    let window: MainWindowModel?
    let message: ListedMessage?

    var body: some View {
        ForEach(ShareForm.allCases, id: \.self) { form in
            Button(form.title(for: message)) {
                if let window, let message { window.sharing.share(message, as: form) }
            }
            .disabled(message == nil || form == .attachments && message?.attachmentCount == 0)
        }
    }
}

/// The items for the photos and videos of a moment, for every menu.
struct MomentSharingItems: View {
    let window: MainWindowModel
    let moment: Moment
    let inboxID: Int

    var body: some View {
        let files = moment.files(inboxID: inboxID)
        let shown = files.first { $0.file == window.preview.selected } ?? files.first
        if let shown {
            Button(shown.isVideo ? .Sharing.thisVideo : .Sharing.thisPhoto) {
                window.sharing.share([shown.file], of: moment)
            }
        }
        if files.count > 1 {
            Button(.Sharing.allFiles(count: files.count)) { window.sharing.share(files.map(\.file), of: moment) }
        }
    }
}

/// The items that share the open message or moment, in the Message menu.
struct SharingMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        Menu(.Sharing.share) {
            if let window, let moment = window.openMoment, let inboxID = window.mailbox?.inboxID {
                MomentSharingItems(window: window, moment: moment, inboxID: inboxID)
            } else {
                ShareFormItems(window: window, message: window?.sharedMessage)
            }
        }
        .disabled(window?.sharing.isWorking == true)
        Button(.Sharing.copyText) { if let window, let message = window.sharedMessage { window.sharing.copyText(of: message) } }
            .disabled(window?.sharedMessage == nil)
        Divider()
    }
}

/// The same items for messages that were clicked with the right button.
struct SharingContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>

    /// Sharing never loads a message that was not opened: that could mark it as read.
    private var message: ListedMessage? {
        guard keys.count == 1, let message = keys.first.flatMap(window.services.library.message) else { return nil }
        return message.hasDetail ? message : nil
    }

    var body: some View {
        if keys.count == 1 {
            Menu(.Sharing.share) { ShareFormItems(window: window, message: message) }
                .disabled(message == nil || window.sharing.isWorking)
            Button(.Sharing.copyText) { if let message { window.sharing.copyText(of: message) } }
                .disabled(message == nil)
            Divider()
        }
    }
}

struct SharingToolbarItems: CustomizableToolbarContent {
    let window: MainWindowModel

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "share") { ShareButton(window: window) }
    }
}

private struct ShareButton: View {
    let window: MainWindowModel

    private var isEnabled: Bool {
        window.mailbox?.kind == .moments ? !window.openMomentFiles.isEmpty : window.sharedMessage != nil
    }

    var body: some View {
        Menu {
            if let moment = window.openMoment, let inboxID = window.mailbox?.inboxID {
                MomentSharingItems(window: window, moment: moment, inboxID: inboxID)
            } else {
                ShareFormItems(window: window, message: window.sharedMessage)
            }
        } label: {
            Label(.Sharing.share, systemImage: "square.and.arrow.up")
        }
        .menuIndicator(.hidden)
        .help(Text(.Sharing.shareHelp))
        .disabled(!isEnabled || window.sharing.isWorking)
        .background(ShareAnchor(sharing: window.sharing))
    }
}

/// Tells the share menu where the button is.
private struct ShareAnchor: NSViewRepresentable {
    let sharing: SharingModel

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        sharing.anchor = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { sharing.anchor = view }
}
