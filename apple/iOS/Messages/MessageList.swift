import ClassApp
import SwiftUI
import TriageKit

/// The messages of a mailbox. Pulling it down checks for new ones, and a tap opens a message.
struct MessageList: View {
    let screen: MainScreenModel
    @Bindable var reading: ReadingModel
    let kind: MailboxKind
    private var services: TriageServices { screen.services }

    var body: some View {
        let messages = screen.inbox?.messages(in: kind) ?? []
        List(selection: $reading.key) {
            Section {
                SyncNotice(services: services, inbox: screen.inbox) { screen.isSigningIn = true }
                    .selectionDisabled()
                if messages.isEmpty {
                    emptyList
                        .frame(maxWidth: .infinity, minHeight: 320)
                        .listRowSeparator(.hidden)
                        .selectionDisabled()
                } else {
                    ForEach(messages) { message in
                        MessageRow(message: message, isOpen: message.key == reading.key)
                            .accessibilityAction { reading.key = message.key }
                            .contextMenu { NewRuleButton(screen: screen, message: message) }
                    }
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
            .selectionDisabled()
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
