import SwiftUI
import TriageKit

/// The swipe actions of a row, on the same sides as in Mail.
struct ActionsRowModifier: ViewModifier {
    let actions: ActionsModel
    let message: ListedMessage

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading) {
                if message.canBeMarkedRead {
                    Button(.Actions.markRead, systemImage: "envelope.open") { actions.markRead([message]) }
                        .tint(.blue)
                } else if message.canBeMarkedUnread {
                    Button(.Actions.markUnread, systemImage: "envelope.badge") { actions.markUnread([message]) }
                        .tint(.blue)
                }
            }
            .swipeActions(edge: .trailing) {
                Button(.Actions.delete, systemImage: "trash", role: .destructive) { actions.delete([message]) }
            }
    }
}

/// Asks before everything in a mailbox is deleted.
struct DeleteAllQuestionModifier: ViewModifier {
    let actions: ActionsModel

    func body(content: Content) -> some View {
        content.confirmationDialog(
            Text(.Actions.deleteAllTitle(count: actions.question?.keys.count ?? 0)), isPresented: isAsking,
            titleVisibility: .visible, presenting: actions.question
        ) { question in
            Button(.Actions.deleteAllConfirm, role: .destructive) { actions.deleteAll(question) }
        } message: { question in
            Text(verbatim: question.explanation)
        }
    }

    private var isAsking: Binding<Bool> {
        Binding { actions.question != nil } set: { if !$0 { actions.question = nil } }
    }
}

extension ActionsModel.DeleteAllQuestion {
    /// What the title does not say.
    var explanation: String {
        var parts: [LocalizedStringResource] = []
        if includesHidden { parts.append(.Actions.deleteAllHidden) }
        if hasMore { parts.append(.Actions.deleteAllOlder) }
        parts.append(.Actions.deleteAllUndo(seconds: Int(ChangeDelivery.deletionHold)))
        return parts.map { String(localized: $0) }.joined(separator: " ")
    }
}

/// Says above the list that the server did not accept changes. It stays until the person has seen it.
struct RejectionNotice: View {
    let changes: ChangeDelivery

    var body: some View {
        if let rejection = changes.rejection {
            NoticeRow(
                systemImage: "exclamationmark.triangle", text: .Actions.rejected(count: rejection.count),
                detail: rejection.message.isEmpty ? nil : .Sync.serverSays(message: rejection.message)
            ) {
                Button(.Actions.ok) { changes.dismissRejection() }
            }
        }
    }
}
