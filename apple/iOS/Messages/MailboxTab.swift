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
    private var isSelecting: Bool { screen.reading?.isSelecting == true }

    func body(content: Content) -> some View {
        let inboxes = screen.services.library.inboxes
        content
            .navigationSubtitle(Text(verbatim: screen.inbox?.inbox.title ?? ""))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                if inboxes.count > 1, !isSelecting {
                    ToolbarTitleMenu { ForEach(inboxes) { item(for: $0) } }
                }
            }
    }

    private func item(for inbox: InboxContents) -> some View {
        let unread = inbox.unreadCount(in: .important) + inbox.unreadCount(in: .routine)
        // A picker would leave out the second text.
        return Toggle(isOn: isChosen(inbox.id)) {
            Text(verbatim: inbox.inbox.title)
            if unread > 0 { Text(.Messages.unreadCount(count: unread)) }
        }
    }

    private func isChosen(_ id: Int) -> Binding<Bool> {
        Binding { screen.inboxID == id } set: { _ in screen.inboxID = id }
    }
}
