import SwiftUI
import TriageKit

/// The tabs, with one line for each, and the sheets over them.
struct MainTabs: View {
    @Bindable var screen: MainScreenModel
    private var library: MailLibrary { screen.services.library }

    var body: some View {
        TabView(selection: $screen.tab) {
            Tab(value: .important) { MailboxTab(screen: screen, kind: .important) } label: { label(.important) }
                .badge(screen.inbox?.unreadCount(in: .important) ?? 0)
            Tab(value: .routine) { MailboxTab(screen: screen, kind: .routine) } label: { label(.routine) }
            Tab(value: .moments) { MomentsTab(screen: screen) } label: { label(.moments) }
            // The system gives this one its name, picture and place.
            Tab(value: .search, role: .search) { SearchTab(screen: screen) }
        }
        .sheet(isPresented: $screen.isSigningIn) { RenewSessionSheet() }
        .sheet(isPresented: $screen.isInSettings) { SettingsSheet(screen: screen) }
        .onChange(of: library.inboxes, initial: true) { screen.followLibrary() }
        .onChange(of: library.isLoaded) { screen.followLibrary() }
        .onDisappear {
            // After a logout, the next session starts without an open sheet.
            screen.reset()
        }
    }

    private func label(_ kind: MailboxKind) -> some View {
        Label { Text(kind.title) } icon: { Image(systemName: kind.systemImage) }
    }
}

/// What a tab without messages has: its own navigation, the button for the settings and the bars above the tab bar.
/// `ReadingSplit` has the same for a tab with messages.
struct TabFrame<Content: View>: View {
    let screen: MainScreenModel
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            content
                .toolbar { SettingsToolbarItem(screen: screen) }
                .safeAreaInset(edge: .bottom) { BottomBars(screen: screen) }
        }
    }
}
