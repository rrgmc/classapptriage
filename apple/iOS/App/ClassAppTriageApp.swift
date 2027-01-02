import SwiftUI
import TriageKit

@main
struct ClassAppTriageApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var host = AppHost.shared

    private var app: AppModel { host.app }

    var body: some Scene {
        WindowGroup {
            RootView(screen: app.screen)
                .environment(app)
                .id(ObjectIdentifier(app))
        }
    }
}

/// The sign-in, or the tabs with the messages.
private struct RootView: View {
    let screen: MainScreenModel
    @Environment(AppModel.self) private var app
    private var account: AccountSession { screen.services.account }

    var body: some View {
        Group {
            switch account.state {
            case .starting: Color.clear
            case let state where state.showsMessages: MainTabs(screen: screen)
            default: SignInScreen()
            }
        }
        .modifier(SyncWhenOpened(app: app))
    }
}
