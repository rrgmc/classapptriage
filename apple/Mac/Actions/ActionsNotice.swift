import SwiftUI
import TriageKit

/// Says above the list that a change did not work. It stays until the person has seen it.
struct ActionsNotice: View {
    let window: MainWindowModel

    var body: some View {
        RejectionNotice(changes: window.services.changes)
        if window.actions.cameTooLate {
            NoticeRow(systemImage: "arrow.uturn.backward.circle", text: .Actions.cameTooLate) {
                Button(.Actions.ok) { window.actions.cameTooLate = false }
            }
        }
    }
}
