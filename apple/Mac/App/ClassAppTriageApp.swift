import SwiftUI
import TriageKit

@main
struct ClassAppTriageApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var host = AppHost.shared
    @Environment(\.openWindow) private var openWindow

    private var app: AppModel { host.app }

    var body: some Scene {
        let _ = app.notifications.openMainWindow(with: openWindow)
        Window(.App.appName, id: AppModel.mainWindowID) {
            MainWindow(window: app.window)
                .environment(app)
                .id(ObjectIdentifier(app))
        }
        .defaultSize(width: 1100, height: 700)
        .commands { MenuBar(app: app) }

        Window(Text(.About.licenses), id: LicensesWindow.id) { LicensesWindow() }
            .windowResizability(.contentMinSize)
            .commandsRemoved()
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)

        Settings {
            SettingsWindow()
                .environment(app)
                .id(ObjectIdentifier(app))
        }
    }
}
