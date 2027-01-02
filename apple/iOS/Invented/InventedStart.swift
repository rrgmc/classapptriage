#if DEBUG
    import InventedClassApp
    import SwiftUI
    import TriageKit
    import UIKit

    /// Opens a screen at the start, for the pictures that `simctl` takes. `apple/README.md` lists the arguments.
    enum InventedStart {
        static func run(_ app: AppModel) async {
            guard InventedMode.isOn, !InventedMode.isTesting else { return }
            // The demo starts the same way as from the sign-in, and then this runs for it.
            if InventedMode.has("--demo"), app.exitDemo == nil { return AppHost.shared.startDemo() }
            let services = app.services
            // The lists are enough. The contents of the messages take longer.
            while services.sync.isSyncing, app.screen.inbox?.lastSync == nil {
                try? await Task.sleep(for: .milliseconds(50))
            }
            if let login = InventedMode.value(of: "--sign-in") {
                await services.account.signIn(login: login, password: InventedMode.value(of: "--password") ?? "x")
            }
            if InventedMode.has("--later-offline") || InventedMode.has("--later-expired") {
                var behavior = InventedMode.server.behavior
                behavior.isOffline = InventedMode.has("--later-offline")
                behavior.isSessionExpired = InventedMode.has("--later-expired")
                InventedMode.server.behavior = behavior
                services.sync.sync(again: true)
                await services.sync.waitUntilDone()
            }
            if let inbox = InventedMode.value(of: "--inbox").flatMap({ Int($0) }) { app.screen.inboxID = inbox }
            if let tab = InventedMode.value(of: "--tab").flatMap(AppTab.init(rawValue:)) { app.screen.tab = tab }
            if InventedMode.has("--renew") { app.screen.isSigningIn = true }
            if InventedMode.has("--settings") { app.screen.isInSettings = true }
            if InventedMode.has("--landscape") {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                }
            }
            await InventedTaps.run()
        }
    }

    /// The faults of the invented server, in the settings.
    struct InventedSection: View {
        var body: some View {
            Section { InventedMenuItems(server: InventedMode.server) } header: { Text(verbatim: "Invented") }
        }
    }
#endif
