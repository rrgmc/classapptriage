import TriageKit

extension MainWindowModel: ActionsScreen {
    /// The messages of the mailbox, also those that a search hides.
    var wholeMailbox: [ListedMessage] { mailbox.map { services.library.messages(in: $0) } ?? [] }

    /// Whether the mailbox has the commands for all of its messages.
    var hasMailboxActions: Bool { mailbox?.kind == .routine }

    /// Selects the message below the deleted ones or, without one, the message above them.
    func deselect(_ deleted: [MessageKey], hidden: Set<MessageKey>) -> (() -> Void)? {
        guard !selection.isDisjoint(with: deleted) else { return nil }
        let (oldMailbox, oldSelection) = (mailbox, selection)
        let remaining = selection.subtracting(deleted)
        if remaining.isEmpty {
            let list = messages.map(\.key)
            let last = list.lastIndex { deleted.contains($0) } ?? 0
            let next = list.dropFirst(last).first { !hidden.contains($0) } ?? list.prefix(last).last { !hidden.contains($0) }
            selection = next.map { [$0] } ?? []
        } else {
            selection = remaining
        }
        return { [weak self] in self?.select(oldSelection, in: oldMailbox) }
    }

    private func select(_ keys: Set<MessageKey>, in oldMailbox: Mailbox?) {
        guard mailbox == oldMailbox else { return }
        // A single message opens, which would mark an unread one as read.
        if keys.count == 1, let key = keys.first, services.library.message(key)?.isRead != true { return }
        selection = keys
    }
}
