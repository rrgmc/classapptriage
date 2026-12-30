import ClassApp
import SwiftUI
import TriageKit

/// The messages of the selected mailbox.
struct MessageList: View {
    @Bindable var window: MainWindowModel
    private var services: TriageServices { window.services }

    var body: some View {
        VStack(spacing: 0) {
            SyncNotice(window: window).layoutPriority(1)
            list
        }
        .modifier(SearchModifier(window: window))
        .navigationTitle(Text(window.search.title ?? window.mailbox?.kind.title ?? .App.appName))
        .navigationSubtitle(Text(verbatim: subtitle))
    }

    private var list: some View {
        let messages = window.messages
        return ScrollViewReader { proxy in
            messageList(messages)
                .onChange(of: window.selection) { _, selection in
                    // Such as for a message that a notification opens. A visible one does not move.
                    if selection.count == 1, let key = selection.first { proxy.scrollTo(key) }
                }
        }
    }

    private func messageList(_ messages: [ListedMessage]) -> some View {
        List(selection: $window.selection) {
            ForEach(messages) { message in
                MessageRow(message: message)
                    .modifier(ActionsRowModifier(window: window, message: message))
                    .listRowBackground(UnreadBackground(isUnread: message.isRead == false))
                    .tag(message.key)
            }
            if !messages.isEmpty, window.inbox?.hasMore == true {
                LoadOlderButton(window: window)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .selectionDisabled()
            }
        }
        .contextMenu(forSelectionType: MessageKey.self) { keys in
            if !keys.isEmpty {
                ActionsContextMenuItems(window: window, keys: keys)
                RulesContextMenuItems(window: window, keys: keys)
                SharingContextMenuItems(window: window, keys: keys)
                ReaderContextMenuItems(keys: keys)
            }
        }
        .onKeyPress(.space) {
            guard let file = window.preview.target else { return .ignored }
            window.preview.toggle(file)
            return .handled
        }
        .overlay { if messages.isEmpty { emptyList } }
        .modifier(ActionsListModifier(window: window))
    }

    private var subtitle: String {
        guard let mailbox = window.mailbox, let inbox = window.inbox else { return "" }
        if window.search.isActive { return String(localized: .Search.found(count: window.messages.count)) }
        let unread = inbox.unreadCount(in: mailbox.kind)
        let name = inbox.inbox.fullname
        return unread == 0 ? name : String(localized: .Messages.subtitle(inbox: name, count: unread))
    }

    @ViewBuilder private var emptyList: some View {
        if window.search.isActive {
            NoSearchResults(search: window.search)
        } else if window.inbox?.lastSync == nil {
            if services.sync.isSyncing || !services.library.isLoaded {
                ProgressView()
            } else {
                ContentUnavailableView(.Messages.notLoaded, systemImage: "tray")
            }
        } else {
            ContentUnavailableView {
                Label(
                    window.mailbox?.kind == .routine ? .Messages.noRoutine : .Messages.noImportant,
                    systemImage: "tray")
            } actions: {
                if window.inbox?.hasMore == true { LoadOlderButton(window: window) }
            }
        }
    }
}

private struct LoadOlderButton: View {
    let window: MainWindowModel

    var body: some View {
        Button(.Messages.loadOlder) { window.loadOlderMessages() }
            .disabled(!window.canLoadOlderMessages)
    }
}

extension MainWindowModel {
    var canLoadOlderMessages: Bool {
        inbox?.hasMore == true && services.account.state == .signedIn && !services.sync.isSyncing
    }

    func loadOlderMessages() {
        guard let id = inbox?.id else { return }
        Task { await services.loadOlderMessages(inboxID: id) }
    }
}

/// The items for the list, in the Mailbox menu.
struct MessageListMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        Button(.Messages.loadOlder) { window?.loadOlderMessages() }
            .disabled(window?.canLoadOlderMessages != true)
    }
}
