import SwiftUI
import TriageKit

@main
struct ClassAppTriageApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var app = AppModel.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        let _ = app.notifications.openMainWindow(with: openWindow)
        Window(.App.appName, id: AppModel.mainWindowID) {
            MainWindow(window: app.window)
                .environment(app)
        }
        .defaultSize(width: 1100, height: 700)
        .commands { MenuBar(app: app) }

        Settings {
            SettingsWindow()
                .environment(app)
        }
    }
}
