import SwiftUI
import TriageKit

/// The items for the selected messages, at the top of the Message menu.
struct ActionsMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        let messages = window?.selectedMessages ?? []
        let canMarkRead = messages.contains(where: \.canBeMarkedRead)
        let canMarkUnread = messages.contains(where: \.canBeMarkedUnread)
        let shortcut = KeyboardShortcut("u", modifiers: [.command, .shift])
        // The shortcut switches: it belongs to the item that changes the most.
        let switchesToUnread = !canMarkRead && canMarkUnread

        Button(.Actions.markRead) { window?.actions.markRead(messages) }
            .keyboardShortcut(switchesToUnread ? nil : shortcut)
            .disabled(!canMarkRead)
        Button(.Actions.markUnread) { window?.actions.markUnread(messages) }
            .keyboardShortcut(switchesToUnread ? shortcut : nil)
            .disabled(!canMarkUnread)
        Button(.Actions.delete) { window?.actions.delete(messages) }
            .keyboardShortcut(window?.isEditingText == true ? nil : KeyboardShortcut(.delete, modifiers: []))
            .disabled(messages.isEmpty)
        Divider()
    }
}

/// The items for a whole mailbox, in the Mailbox menu.
struct ActionsMailboxMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        MarkAllReadButton(window: window)
        DeleteAllButton(window: window)
        Divider()
    }
}

private struct MarkAllReadButton: View {
    let window: MainWindowModel?

    var body: some View {
        let messages = window?.hasMailboxActions == true ? window?.wholeMailbox ?? [] : []
        Button { window?.actions.markRead(messages) } label: {
            Label(.Actions.markAllRead, systemImage: "envelope.open")
        }
        .disabled(!messages.contains(where: \.canBeMarkedRead))
    }
}

private struct DeleteAllButton: View {
    let window: MainWindowModel?

    var body: some View {
        Button { window?.actions.askToDeleteAll() } label: {
            Label(.Actions.deleteAll, systemImage: "trash")
        }
        .disabled(window?.hasMailboxActions != true || window?.wholeMailbox.isEmpty != false)
    }
}

/// The items for messages that were clicked with the right button, at the top of their menu. It leaves
/// out what does not apply, as context menus do.
struct ActionsContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>

    var body: some View {
        let messages = window.messages.filter { keys.contains($0.key) }
        if messages.contains(where: \.canBeMarkedRead) {
            Button(.Actions.markRead) { window.actions.markRead(messages) }
        }
        if messages.contains(where: \.canBeMarkedUnread) {
            Button(.Actions.markUnread) { window.actions.markUnread(messages) }
        }
        Button(.Actions.delete) { window.actions.delete(messages) }
        Divider()
    }
}

struct ActionsToolbarItems: CustomizableToolbarContent {
    let window: MainWindowModel

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "actions.read") { SwitchReadButton(window: window) }
        ToolbarItem(id: "actions.delete") {
            Button { window.actions.delete(window.selectedMessages) } label: {
                Label(.Actions.delete, systemImage: "trash")
            }
            .help(Text(.Actions.deleteHelp))
            .disabled(window.selectedMessages.isEmpty)
        }
        ToolbarItem(id: "actions.markAllRead") {
            MarkAllReadButton(window: window)
                .help(Text(.Actions.markAllReadHelp))
        }
        .defaultCustomization(.hidden)
        ToolbarItem(id: "actions.deleteAll") {
            DeleteAllButton(window: window)
                .help(Text(.Actions.deleteAllHelp))
        }
        .defaultCustomization(.hidden)
    }
}

/// Marks the selected messages as read or, when they all are, as unread.
private struct SwitchReadButton: View {
    let window: MainWindowModel

    var body: some View {
        let messages = window.selectedMessages
        let marksUnread = !messages.isEmpty && !messages.contains(where: \.canBeMarkedRead)
        Button {
            if marksUnread { window.actions.markUnread(messages) } else { window.actions.markRead(messages) }
        } label: {
            Label(
                marksUnread ? .Actions.markUnread : .Actions.markRead,
                systemImage: marksUnread ? "envelope.badge" : "envelope.open")
        }
        .help(Text(marksUnread ? .Actions.markUnreadHelp : .Actions.markReadHelp))
        .disabled(!messages.contains { marksUnread ? $0.canBeMarkedUnread : $0.canBeMarkedRead })
    }
}

/// The swipe actions of a row, on the same sides as in Mail.
struct ActionsRowModifier: ViewModifier {
    let window: MainWindowModel
    let message: ListedMessage

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading) {
                if message.canBeMarkedRead {
                    Button(.Actions.markRead, systemImage: "envelope.open") { window.actions.markRead([message]) }
                        .tint(.blue)
                } else if message.canBeMarkedUnread {
                    Button(.Actions.markUnread, systemImage: "envelope.badge") { window.actions.markUnread([message]) }
                        .tint(.blue)
                }
            }
            .swipeActions(edge: .trailing) {
                Button(.Actions.delete, systemImage: "trash", role: .destructive) { window.actions.delete([message]) }
            }
    }
}

/// Goes around the list: takes the Delete key and Delete in the Edit menu, hands over the window's undo
/// manager, and asks before everything is deleted.
struct ActionsListModifier: ViewModifier {
    let window: MainWindowModel
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        let messages = window.selectedMessages
        content
            .onDeleteCommand(perform: messages.isEmpty ? nil : { window.actions.delete(messages) })
            .onChange(of: undoManager.map(ObjectIdentifier.init), initial: true) {
                window.actions.undoManager = undoManager
            }
            .confirmationDialog(
                Text(.Actions.deleteAllTitle(count: window.actions.question?.keys.count ?? 0)), isPresented: isAsking,
                presenting: window.actions.question
            ) { question in
                Button(.Actions.deleteAllConfirm, role: .destructive) { window.actions.deleteAll(question) }
            } message: { question in
                Text(verbatim: question.explanation)
            }
    }

    private var isAsking: Binding<Bool> {
        Binding { window.actions.question != nil } set: { if !$0 { window.actions.question = nil } }
    }
}

extension ActionsModel.DeleteAllQuestion {
    /// What the title does not say.
    var explanation: String {
        var parts: [LocalizedStringResource] = []
        if includesHidden { parts.append(.Actions.deleteAllHidden) }
        if hasMore { parts.append(.Actions.deleteAllOlder) }
        parts.append(.Actions.deleteAllUndo(seconds: Int(ChangeDelivery.deletionHold)))
        return parts.map { String(localized: $0) }.joined(separator: " ")
    }
}
