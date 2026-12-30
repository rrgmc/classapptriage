import SwiftUI
import TriageKit

/// Says above the list that a change did not work. It stays until the person has seen it.
struct ActionsNotice: View {
    let window: MainWindowModel
    private var changes: ChangeDelivery { window.services.changes }

    var body: some View {
        if let rejection = changes.rejection {
            NoticeRow(
                systemImage: "exclamationmark.triangle", text: .Actions.rejected(count: rejection.count),
                detail: rejection.message.isEmpty ? nil : .Sync.serverSays(message: rejection.message)
            ) {
                Button(.Actions.ok) { changes.dismissRejection() }
            }
        }
        if window.actions.cameTooLate {
            NoticeRow(systemImage: "arrow.uturn.backward.circle", text: .Actions.cameTooLate) {
                Button(.Actions.ok) { window.actions.cameTooLate = false }
            }
        }
    }
}
