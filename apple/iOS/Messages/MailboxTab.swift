import ClassApp
import SwiftUI
import TriageKit

/// The Important or the Routine messages of the inbox.
struct MailboxTab: View {
    let screen: MainScreenModel
    let kind: MailboxKind

    var body: some View {
        if let reading = screen.readings[AppTab(kind)] {
            ReadingSplit(screen: screen, reading: reading) {
                MessageList(screen: screen, reading: reading, kind: kind)
            }
        }
    }
}

/// Names the inbox below the title. With several inboxes, the title is a menu that chooses one for all tabs.
struct InboxTitle: ViewModifier {
    let screen: MainScreenModel

    func body(content: Content) -> some View {
        let inboxes = screen.services.library.inboxes
        let named = content
            .navigationSubtitle(Text(verbatim: screen.inbox?.inbox.title ?? ""))
            .toolbarTitleDisplayMode(.inline)
        if inboxes.count > 1 {
            named.toolbarTitleMenu {
                ForEach(inboxes) { inbox in
                    let unread = inbox.unreadCount(in: .important) + inbox.unreadCount(in: .routine)
                    // A picker would leave out the second text.
                    Toggle(isOn: isChosen(inbox.id)) {
                        Text(verbatim: inbox.inbox.title)
                        if unread > 0 { Text(.Messages.unreadCount(count: unread)) }
                    }
                }
            }
        } else {
            named
        }
    }

    private func isChosen(_ id: Int) -> Binding<Bool> {
        Binding { screen.inboxID == id } set: { _ in screen.inboxID = id }
    }
}
