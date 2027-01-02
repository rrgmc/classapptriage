import SwiftUI
import TriageKit

/// The tabs, with one line for each.
struct MainTabs: View {
    @Bindable var screen: MainScreenModel

    private var unread: Int { screen.inbox?.unreadCount(in: .important) ?? 0 }

    var body: some View {
        if #available(iOS 18, *) {
            TabView(selection: $screen.tab) {
                Tab(value: .important) { MailboxTab(screen: screen, kind: .important) } label: { label(.important) }
                    .badge(unread)
                Tab(value: .routine) { MailboxTab(screen: screen, kind: .routine) } label: { label(.routine) }
                Tab(value: .moments) { MomentsTab(screen: screen) } label: { label(.moments) }
                // The system gives this one its name, picture and place.
                Tab(value: .search, role: .search) { SearchTab(screen: screen) }
            }
        } else {
            TabView(selection: $screen.tab) {
                MailboxTab(screen: screen, kind: .important).tabItem { label(.important) }.badge(unread)
                    .tag(AppTab.important)
                MailboxTab(screen: screen, kind: .routine).tabItem { label(.routine) }.tag(AppTab.routine)
                MomentsTab(screen: screen).tabItem { label(.moments) }.tag(AppTab.moments)
                SearchTab(screen: screen).tabItem { Label(.Search.prompt, systemImage: "magnifyingglass") }
                    .tag(AppTab.search)
            }
        }
    }

    private func label(_ kind: MailboxKind) -> some View {
        Label { Text(kind.title) } icon: { Image(systemName: kind.systemImage) }
    }
}
