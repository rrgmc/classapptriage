import QuickLook
import SwiftUI
import TriageKit

/// The inboxes, the list and the open message side by side, as on the Mac.
struct MainColumns: View {
    let screen: MainScreenModel
    /// Whether the sidebar has room next to the other two. Otherwise a button shows it.
    let showsSidebar: Bool
    @State private var visibility: NavigationSplitViewVisibility
    @State private var barsHeight: CGFloat = 0

    init(screen: MainScreenModel, showsSidebar: Bool) {
        self.screen = screen
        self.showsSidebar = showsSidebar
        // A change just after the columns appear can be lost.
        _visibility = State(initialValue: Self.visibility(showsSidebar))
    }

    private static func visibility(_ showsSidebar: Bool) -> NavigationSplitViewVisibility {
        showsSidebar ? .all : .doubleColumn
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            InboxSidebar(screen: screen)
                .navigationSplitViewColumnWidth(Arrangement.sidebarWidth)
        } content: {
            // Each list starts at its top.
            list
                .id(SidebarItem(screen))
                .safeAreaPadding(.bottom, barsHeight)
                .overlay(alignment: .bottom) {
                    BottomBars(screen: screen, reading: screen.reading)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { barsHeight = $0 }
                }
                .navigationSplitViewColumnWidth(min: Arrangement.listWidth, ideal: 320, max: 400)
        } detail: {
            detail
                .toolbarTitleDisplayMode(.inline)
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: showsSidebar) { visibility = Self.visibility(showsSidebar) }
        // Where it lies over the list, the sidebar makes room for what was chosen.
        .onChange(of: SidebarItem(screen)) { if !showsSidebar { visibility = .doubleColumn } }
        .onChange(of: screen.tab) { if screen.tab != .moments { screen.moments.stopVideo() } }
    }

    @ViewBuilder private var list: some View {
        if let kind = screen.tab.kind, kind != .moments, let reading = screen.reading {
            MessageList(screen: screen, reading: reading, kind: kind)
        } else if let reading = screen.reading {
            SearchList(screen: screen, reading: reading)
        } else {
            MomentsList(screen: screen, moments: screen.moments)
        }
    }

    @ViewBuilder private var detail: some View {
        if let reading = screen.reading {
            @Bindable var preview = reading.preview
            MessageScreen(screen: screen, reading: reading)
                .quickLookPreview($preview.shown, in: preview.urls)
        } else {
            @Bindable var preview = screen.moments.preview
            MomentScreen(screen: screen)
                .quickLookPreview($preview.shown, in: preview.urls)
        }
    }
}

/// What the sidebar can choose: a mailbox of an inbox, or the search.
enum SidebarItem: Hashable {
    case mailbox(Mailbox)
    case search

    /// What the screens show now.
    init?(_ screen: MainScreenModel) {
        guard let inboxID = screen.inboxID else { return nil }
        self = screen.tab.kind.map { .mailbox(Mailbox(inboxID: inboxID, kind: $0)) } ?? .search
    }

    func show(in screen: MainScreenModel) {
        switch self {
        case .mailbox(let mailbox):
            screen.inboxID = mailbox.inboxID
            screen.tab = AppTab(mailbox.kind)
        case .search: screen.tab = .search
        }
    }
}

/// The mailboxes of every inbox, and the search. The search looks at the inbox that was shown before.
struct InboxSidebar: View {
    let screen: MainScreenModel

    var body: some View {
        List(selection: selection) {
            ForEach(screen.services.library.inboxes) { inbox in
                Section {
                    ForEach(MailboxKind.allCases, id: \.self) { kind in
                        Label { Text(kind.title) } icon: { Image(systemName: kind.systemImage) }
                            .badge(inbox.unreadCount(in: kind))
                            .tag(SidebarItem.mailbox(Mailbox(inboxID: inbox.id, kind: kind)))
                    }
                } header: {
                    Text(verbatim: inbox.inbox.title)
                }
            }
            Section { Label(.Search.prompt, systemImage: "magnifyingglass").tag(SidebarItem.search) }
        }
        .listStyle(.sidebar)
        .toolbar { SettingsToolbarItem(screen: screen, placement: .topBarTrailing) }
    }

    private var selection: Binding<SidebarItem?> {
        Binding {
            SidebarItem(screen)
        } set: { item in
            item?.show(in: screen)
        }
    }
}
