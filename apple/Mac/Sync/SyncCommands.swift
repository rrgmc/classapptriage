import SwiftUI
import TriageKit

/// The item that checks for messages, in the File menu.
struct SyncMenuItems: View {
    let app: AppModel

    var body: some View {
        Button(.Sync.syncNow) { app.services.sync.sync() }
            .keyboardShortcut("r")
            .disabled(app.services.account.state != .signedIn || app.services.sync.isSyncing)
    }
}

struct SyncToolbarItem: CustomizableToolbarContent {
    let window: MainWindowModel
    private var services: TriageServices { window.services }

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "sync") {
            Button { services.sync.sync() } label: {
                Label(.Sync.syncNow, systemImage: "arrow.clockwise")
            }
            .help(Text(.Sync.syncHelp))
            .disabled(services.account.state != .signedIn || services.sync.isSyncing)
        }
    }
}
