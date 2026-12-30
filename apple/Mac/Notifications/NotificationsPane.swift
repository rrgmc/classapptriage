import SwiftUI
import TriageKit

/// The notifications in the settings.
struct NotificationsPane: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = app.services.settings
        Form {
            Section {
                Toggle(
                    .Notifications.notify,
                    isOn: Binding { settings.notifiesImportant } set: { app.notifications.setNotifies($0) })
                if settings.notifiesImportant, app.notifications.permission == .denied {
                    HStack(alignment: .firstTextBaseline) {
                        Label(.Notifications.denied, systemImage: "bell.slash")
                        Spacer()
                        Button(.Notifications.openSettings) { openURL(systemSettings) }
                    }
                }
            } footer: {
                Text(.Notifications.allowed)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle(.Notifications.badge, isOn: $settings.showsBadge)
            }
        }
        .formStyle(.grouped)
        .task { await app.notifications.readPermission() }
    }

    /// The pane of the System Settings with the notifications of this app.
    private var systemSettings: URL {
        URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id="
                + (Bundle.main.bundleIdentifier ?? ""))!
    }
}
