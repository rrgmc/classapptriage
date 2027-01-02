import SwiftUI
import TriageKit
import UIKit

/// The notifications, the badge and the background checks in the settings.
struct NotificationsSections: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let model = app.notifications
        @Bindable var settings = app.services.settings
        Section {
            Toggle(.Notifications.notify, isOn: Binding { settings.notifiesImportant } set: { model.setNotifies($0) })
            Toggle(.Notifications.badge, isOn: Binding { settings.showsBadge } set: { setShowsBadge($0) })
            // The badge needs the same permission.
            if settings.notifiesImportant || settings.showsBadge, model.isPermissionKnown {
                switch model.permission {
                case .allowed: EmptyView()
                case .undetermined: Button(.Notifications.allow) { Task { await model.askForPermission() } }
                case .denied:
                    SystemSettingsHint(
                        systemImage: "bell.slash", text: .Notifications.denied,
                        address: UIApplication.openNotificationSettingsURLString)
                }
            }
        } header: {
            Text(.Notifications.title)
        } footer: {
            Text(.Notifications.allowed)
        }
        .task(id: phase) {
            // The person may come back from the settings of the system.
            guard phase == .active else { return }
            app.backgroundChecks?.readRefresh()
            await model.readPermission()
        }
        if let checks = app.backgroundChecks {
            Section {
                Toggle(.Notifications.check, isOn: $settings.checksInBackground)
                if settings.checksInBackground {
                    switch checks.refresh {
                    case .on: EmptyView()
                    case .off:
                        SystemSettingsHint(
                            systemImage: "arrow.clockwise.circle", text: .Notifications.refreshOff,
                            address: UIApplication.openSettingsURLString)
                    case .restricted:
                        SystemSettingsHint(systemImage: "arrow.clockwise.circle", text: .Notifications.refreshRestricted)
                    }
                }
            } footer: {
                Text(.Notifications.checkHelp)
            }
        }
    }

    private func setShowsBadge(_ isOn: Bool) {
        app.services.settings.showsBadge = isOn
        if isOn { Task { await app.notifications.askForPermission() } }
    }
}

/// Says that iOS does not allow something, and leads to the place where the person can change it.
private struct SystemSettingsHint: View {
    let systemImage: String
    let text: LocalizedStringResource
    /// Nil when the person cannot change it.
    var address: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        Label(text, systemImage: systemImage).foregroundStyle(.secondary)
        if let address, let url = URL(string: address) {
            Button(.Notifications.openSettings) { openURL(url) }
        }
    }
}
