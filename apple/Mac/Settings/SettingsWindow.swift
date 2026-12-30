import SwiftUI

/// The settings. A feature adds its pane here, and keeps the pane itself in its own folder.
struct SettingsWindow: View {
    var body: some View {
        TabView {
            Tab(.Settings.general, systemImage: "gearshape") { GeneralPane() }
            Tab(.Settings.rules, systemImage: "line.3.horizontal.decrease.circle") { RulesPane() }
            Tab(.Notifications.title, systemImage: "bell.badge") { NotificationsPane() }
            Tab(.Settings.account, systemImage: "person.crop.circle") { AccountPane() }
        }
        .frame(width: 560, height: 460)
    }
}
