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
            // The screen may not be there yet, and the first sync waits for it.
            services.sync.sync()
            // The lists are enough. The contents of the messages take longer.
            while services.sync.isSyncing, !hasLists(services.library) {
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
            // Without a connection, the sync ends before the stored lists are there.
            await services.library.reload()
            app.screen.followLibrary()
            if let inbox = InventedMode.value(of: "--inbox").flatMap({ Int($0) }) { app.screen.inboxID = inbox }
            if let tab = InventedMode.value(of: "--tab").flatMap(AppTab.init(rawValue:)) { app.screen.tab = tab }
            if let id = InventedMode.value(of: "--message").flatMap({ Int($0) }) {
                await openMessage(id, in: app.screen)
            }
            await InventedActions.run(app.screen)
            await openFeatures(app)
            if InventedMode.has("--check") {
                InventedMode.server.update { $0.addNewMessage(summary: "Mensagem nova: importante") }
                await InventedChecks.run(app)
            }
            if InventedMode.has("--renew") { app.screen.isSigningIn = true }
            if InventedMode.has("--settings") { app.screen.isInSettings = true }
            if let id = InventedMode.value(of: "--notification").flatMap({ Int($0) }) {
                await InventedChecks.tapNotification(id, in: app)
            }
            if InventedMode.has("--landscape") {
                // The system refuses to turn the screen while another one slides in.
                try? await Task.sleep(for: .seconds(1))
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { print("--landscape: \($0)") }
                }
            }
            if let part = InventedMode.value(of: "--scroll").flatMap({ Double($0) }) {
                await InventedTaps.scroll(to: part, inSheet: app.screen.isInSettings)
            }
            await InventedTaps.run()
            // A script can wait for this line before it takes a picture.
            print("--ready")
        }

        private static func hasLists(_ library: MailLibrary) -> Bool {
            !library.inboxes.isEmpty && library.inboxes.allSatisfy { $0.lastSync != nil }
        }

        private static func openMessage(_ id: Int, in screen: MainScreenModel) async {
            let library = screen.services.library
            let keys = library.inboxes.map { MessageKey(inboxID: $0.id, messageID: id) }
            guard let key = keys.first(where: { library.message($0) != nil }) else {
                return print("--message: there is no message \(id)")
            }
            screen.open(key)
            await screen.reading?.reader.waitUntilDone()
        }
    }

    /// The faults of the invented server, in the settings.
    struct InventedSection: View {
        @Environment(AppModel.self) private var app

        var body: some View {
            Section {
                InventedMenuItems(server: InventedMode.server)
                Button { Task { await InventedChecks.run(app) } } label: { Text(verbatim: "Check as in the Background") }
            } header: {
                Text(verbatim: "Invented")
            }
        }
    }
#endif
