import ClassApp
import SwiftUI
import TriageKit

/// The messages of a mailbox. Pulling it down checks for new ones.
struct MessageList: View {
    let screen: MainScreenModel
    let kind: MailboxKind
    private var services: TriageServices { screen.services }

    var body: some View {
        let messages = screen.inbox?.messages(in: kind) ?? []
        List {
            Section {
                SyncNotice(services: services, inbox: screen.inbox) { screen.isSigningIn = true }
                if messages.isEmpty {
                    emptyList
                        .frame(maxWidth: .infinity, minHeight: 320)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(messages) { MessageRow(message: $0) }
                    if screen.inbox?.hasMore == true { loadOlder }
                }
            }
            .listSectionSeparator(.hidden, edges: .top)
        }
        .listStyle(.plain)
        .refreshable {
            services.sync.sync()
            await services.sync.waitUntilDone()
        }
        .navigationTitle(Text(kind.title))
        .modifier(InboxTitle(screen: screen))
    }

    private var loadOlder: some View {
        LoadOlderButton(services: services, inbox: screen.inbox)
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowSeparator(.hidden)
    }

    @ViewBuilder private var emptyList: some View {
        if screen.inbox?.lastSync == nil {
            if services.sync.isSyncing || !services.library.isLoaded {
                ProgressView()
            } else {
                ContentUnavailableView(.Messages.notLoaded, systemImage: "tray")
            }
        } else {
            ContentUnavailableView {
                Label(kind == .routine ? .Messages.noRoutine : .Messages.noImportant, systemImage: "tray")
            } actions: {
                if screen.inbox?.hasMore == true { loadOlder }
            }
        }
    }
}
