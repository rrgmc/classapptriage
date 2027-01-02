import SwiftUI
import TriageKit

/// The items for a message in the menu that opens when it is touched and held. It leaves out what does not apply.
struct ActionsContextMenuItems: View {
    let actions: ActionsModel
    let message: ListedMessage

    var body: some View {
        if message.canBeMarkedRead {
            Button(.Actions.markRead, systemImage: "envelope.open") { actions.markRead([message]) }
        }
        if message.canBeMarkedUnread {
            Button(.Actions.markUnread, systemImage: "envelope.badge") { actions.markUnread([message]) }
        }
        Button(.Actions.delete, systemImage: "trash", role: .destructive) { actions.delete([message]) }
    }
}

/// The buttons for the open message. Opening a message marks it as read, so the first one usually takes that back.
struct ActionsToolbarItems: ToolbarContent {
    let actions: ActionsModel
    let message: ListedMessage

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if message.canBeMarkedUnread {
                Button(.Actions.markUnread, systemImage: "envelope.badge") { actions.markUnread([message]) }
            } else if message.canBeMarkedRead {
                Button(.Actions.markRead, systemImage: "envelope.open") { actions.markRead([message]) }
            }
            Button(.Actions.delete, systemImage: "trash") { actions.delete([message]) }
        }
    }
}

/// The menu with the commands for all routine messages, also those that the list does not show.
struct RoutineMenu: ToolbarContent {
    let screen: MainScreenModel

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            let messages = screen.wholeMailbox
            Menu(.Actions.more, systemImage: "ellipsis") {
                Button(.Actions.markAllRead, systemImage: "envelope.open") { screen.actions.markRead(messages) }
                    .disabled(!messages.contains(where: \.canBeMarkedRead))
                Button(.Actions.deleteAll, systemImage: "trash", role: .destructive) { screen.actions.askToDeleteAll() }
                    .disabled(messages.isEmpty)
            }
            .modifier(DeleteAllQuestionModifier(actions: screen.actions))
        }
    }
}
