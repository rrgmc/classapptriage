import SwiftUI
import TriageKit

// The place for milestone M2: marking as read and unread, deleting, undo, and sending the changes.
// The types below are already connected to the rest of the app. Until then they show nothing.

@Observable
final class ActionsModel {
    /// Sends the waiting changes at the start of each sync.
    let sender: (any ChangeSender)? = nil

    func start(_ app: AppModel) {}
}

/// Replaces Undo and Redo in the Edit menu, or adds to them.
struct ActionsUndoCommands: Commands {
    let app: AppModel
    var body: some Commands { EmptyCommands() }
}

/// The items for the selected messages, at the top of the Message menu.
struct ActionsMenuItems: View {
    var body: some View { EmptyView() }
}

/// The items for a whole mailbox, in the Mailbox menu.
struct ActionsMailboxMenuItems: View {
    var body: some View { EmptyView() }
}

/// The items for messages that were clicked with the right button, at the top of their menu.
struct ActionsContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>
    var body: some View { EmptyView() }
}

struct ActionsToolbarItems: CustomizableToolbarContent {
    let window: MainWindowModel
    var body: some CustomizableToolbarContent {
        if false { ToolbarItem(id: "actions.none") { EmptyView() } }
    }
}

/// Goes around each row, such as for swipe actions.
struct ActionsRowModifier: ViewModifier {
    let window: MainWindowModel
    let message: ListedMessage
    func body(content: Content) -> some View { content }
}

/// Goes around the list, such as for the Delete key.
struct ActionsListModifier: ViewModifier {
    let window: MainWindowModel
    func body(content: Content) -> some View { content }
}
