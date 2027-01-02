import SwiftUI
import TriageKit

/// Loads more of the older messages of an inbox, at the end of a list.
struct LoadOlderButton: View {
    let services: TriageServices
    let inbox: InboxContents?

    var body: some View {
        Button(.Messages.loadOlder) {
            if let id = inbox?.id { Task { await services.loadOlderMessages(inboxID: id) } }
        }
        .disabled(!services.canLoadOlderMessages(of: inbox))
    }
}

extension TriageServices {
    func canLoadOlderMessages(of inbox: InboxContents?) -> Bool {
        inbox?.hasMore == true && account.state == .signedIn && !sync.isSyncing
    }
}
