import SwiftUI
import TriageKit

/// Offers to take the last deletion back until it is sent, and says when that came too late.
struct UndoBar: View {
    let actions: ActionsModel

    var body: some View {
        if let deletion = actions.heldDeletion {
            FloatingBar {
                Text(.Actions.deleted(count: deletion.count))
            } buttons: {
                Button(.Actions.undo) { actions.undoDeletion() }.fontWeight(.semibold)
                Button(role: .closeIfKnown) { actions.forgetDeletions() } label: {
                    Label(.Actions.hide, systemImage: "xmark").labelStyle(.iconOnly)
                }
                .tint(.secondary)
            }
            .accessibilityElement(children: .contain)
            .onChange(of: deletion.id, initial: true) { announce(deletion) }
        } else if actions.cameTooLate {
            FloatingBar {
                Text(.Actions.cameTooLate)
            } buttons: {
                Button(.Actions.ok) { actions.cameTooLate = false }.fontWeight(.semibold)
            }
            .accessibilityElement(children: .contain)
            .onAppear { AccessibilityNotification.Announcement(String(localized: .Actions.cameTooLate)).post() }
        }
    }

    private func announce(_ deletion: ActionsModel.HeldDeletion) {
        let parts: [LocalizedStringResource] = [
            .Actions.deleted(count: deletion.count), .Actions.deleteAllUndo(seconds: Int(ChangeDelivery.deletionHold)),
        ]
        AccessibilityNotification.Announcement(parts.map { String(localized: $0) }.joined(separator: " ")).post()
    }
}
