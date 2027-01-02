import SwiftUI
import TriageKit

/// The items that change the mailbox and the inbox, in the Mailbox menu.
struct MailboxMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        ForEach(MailboxKind.available, id: \.self) { kind in
            Toggle(isOn: isShown(kind)) { Text(kind.title) }
                .keyboardShortcut(kind.shortcut)
                .disabled(window?.mailbox == nil)
        }
        Divider()
        if let window, !window.services.library.inboxes.isEmpty {
            ForEach(window.services.library.inboxes) { inbox in
                Toggle(isOn: isShown(inboxID: inbox.id, in: window)) { Text(inbox.inbox.title) }
            }
        } else {
            Button(.Mailboxes.noInbox) {}
                .disabled(true)
        }
    }

    private func isShown(_ kind: MailboxKind) -> Binding<Bool> {
        Binding { window?.mailbox?.kind == kind } set: { _ in window?.show(kind) }
    }

    private func isShown(inboxID: Int, in window: MainWindowModel) -> Binding<Bool> {
        Binding {
            window.mailbox?.inboxID == inboxID
        } set: { _ in
            window.mailbox = Mailbox(inboxID: inboxID, kind: window.mailbox?.kind ?? .important)
        }
    }
}
