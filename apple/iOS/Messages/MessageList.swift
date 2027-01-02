import ClassApp
import SwiftUI
import TriageKit

/// The messages of a mailbox.
struct MessageList: View {
    let screen: MainScreenModel
    let reading: ReadingModel
    let kind: MailboxKind
    private var services: TriageServices { screen.services }

    var body: some View {
        let messages = screen.messages(in: AppTab(kind))
        MessageRows(screen: screen, reading: reading, messages: messages) {
            if messages.isEmpty {
                emptyList.modifier(EmptyListRow())
            } else if screen.inbox?.hasMore == true {
                loadOlder
            }
        }
        .navigationTitle(Text(reading.title ?? kind.title))
        .modifier(InboxTitle(screen: screen))
        .toolbar { if kind == .routine, !reading.isSelecting { RoutineMenu(screen: screen) } }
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

/// A list of messages with what can be done with them, for every tab that has one. Pulling it down checks for new
/// messages, and a tap opens one.
struct MessageRows<Rest: View>: View {
    let screen: MainScreenModel
    let reading: ReadingModel
    let messages: [ListedMessage]
    /// What follows the messages, or stands in for them.
    @ViewBuilder let rest: Rest
    private var services: TriageServices { screen.services }

    var body: some View {
        List(selection: selection) {
            Section {
                Group {
                    RejectionNotice(changes: services.changes)
                    SyncNotice(services: services, inbox: screen.inbox) { screen.isSigningIn = true }
                    if reading === screen.readings[.important] { NotificationsOffer(screen: screen) }
                }
                .selectionDisabled()
                ForEach(messages) { message in
                    MessageRow(message: message, isSelected: selection.wrappedValue.contains(message.key))
                        .modifier(ActionsRowModifier(actions: screen.actions, message: message))
                        .contextMenu { if !reading.isSelecting { menu(for: message) } }
                        .accessibilityAction { activate(message.key) }
                }
                rest
            }
            .listSectionSeparator(.hidden, edges: .top)
        }
        .listStyle(.plain)
        .refreshable {
            services.sync.sync()
            await services.sync.waitUntilDone()
        }
        .modifier(SelectionModifier(screen: screen, reading: reading, messages: messages))
    }

    /// What opens when a message is touched and held. Each feature has one line here, and its items in its folder.
    @ViewBuilder private func menu(for message: ListedMessage) -> some View {
        ActionsContextMenuItems(actions: screen.actions, message: message)
        NewRuleButton(screen: screen, message: message)
    }

    /// The open message or, while several can be selected, the selected ones.
    private var selection: Binding<Set<MessageKey>> {
        Binding {
            reading.selected ?? reading.key.map { [$0] } ?? []
        } set: { keys in
            if reading.isSelecting { reading.selected = keys } else if let key = keys.first { reading.key = key }
        }
    }

    /// What a tap does, for VoiceOver.
    private func activate(_ key: MessageKey) {
        if reading.isSelecting { reading.selected?.formSymmetricDifference([key]) } else { reading.key = key }
    }
}

/// Something in the place of the messages.
struct EmptyListRow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, minHeight: 320)
            .listRowSeparator(.hidden)
            .selectionDisabled()
    }
}
