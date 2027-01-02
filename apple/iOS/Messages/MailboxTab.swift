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

/// The title of a list, with the inbox below it. With several inboxes, the title is a menu that chooses one for all
/// lists.
struct InboxTitle: ViewModifier {
    let screen: MainScreenModel
    let title: LocalizedStringResource
    private var isSelecting: Bool { screen.reading?.isSelecting == true }
    private var inboxes: [InboxContents] { screen.services.library.inboxes }
    private var hasMenu: Bool { inboxes.count > 1 && !isSelecting }
    private var inboxName: Text { Text(verbatim: screen.inbox?.inbox.title ?? "") }

    func body(content: Content) -> some View {
        let titled = content.navigationTitle(Text(title)).toolbarTitleDisplayMode(.inline)
        if #available(iOS 26, *) {
            titled
                .navigationSubtitle(inboxName)
                .toolbar { if hasMenu { ToolbarTitleMenu { items } } }
        } else {
            titled.toolbar {
                ToolbarItem(placement: .principal) {
                    if hasMenu { Menu { items } label: { ownTitle }.tint(.primary) } else { ownTitle }
                }
            }
        }
    }

    /// The title and the inbox, before the system had a subtitle.
    private var ownTitle: some View {
        HStack(spacing: 6) {
            VStack(spacing: 0) {
                Text(title).font(.headline)
                inboxName.font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            if hasMenu {
                Image(systemName: "chevron.down.circle.fill")
                    .imageScale(.small)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var items: some View { ForEach(inboxes) { item(for: $0) } }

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
