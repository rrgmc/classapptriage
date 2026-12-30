import ClassApp
import SwiftUI
import TriageKit

/// The mailboxes of each inbox, and the state of the sync below them.
struct Sidebar: View {
    @Bindable var window: MainWindowModel

    var body: some View {
        List(selection: $window.mailbox) {
            ForEach(window.services.library.inboxes) { inbox in
                Section {
                    ForEach(MailboxKind.available, id: \.self) { kind in
                        Label { Text(kind.title) } icon: { Image(systemName: kind.systemImage) }
                            .badge(inbox.unreadCount(in: kind))
                            .tag(Mailbox(inboxID: inbox.id, kind: kind))
                    }
                } header: {
                    Text(inbox.inbox.title)
                        .help(inbox.inbox.organization?.fullname ?? "")
                }
            }
        }
        .safeAreaBar(edge: .bottom) { SyncStatus(window: window) }
    }
}

extension ViewerEntity {
    /// The name, and whether the school has disabled it.
    var title: String { disabled ? String(localized: .Sidebar.disabledInbox(name: fullname)) : fullname }
}

extension MailboxKind {
    /// The mailboxes that the app offers.
    static var available: [MailboxKind] { allCases.filter(\.isAvailable) }

    var isAvailable: Bool { self != .moments || MomentsFeature.isAvailable }

    var title: LocalizedStringResource {
        switch self {
        case .important: .Sidebar.important
        case .routine: .Sidebar.routine
        case .moments: .Sidebar.moments
        }
    }

    var systemImage: String {
        switch self {
        case .important: "exclamationmark.bubble"
        case .routine: "tray"
        case .moments: "photo.on.rectangle"
        }
    }

    var shortcut: KeyboardShortcut {
        switch self {
        case .important: KeyboardShortcut("1")
        case .routine: KeyboardShortcut("2")
        case .moments: KeyboardShortcut("3")
        }
    }
}
