import TriageKit

extension MainScreenModel: ActionsScreen {
    /// The messages of the list in front.
    var messages: [ListedMessage] { messages(in: tab) }

    /// The selected messages of that list, in its order. Commands act on them.
    var selectedMessages: [ListedMessage] {
        guard let selected = reading?.selected else { return [] }
        return messages.filter { selected.contains($0.key) }
    }

    var wholeMailbox: [ListedMessage] { tab.kind.flatMap { inbox?.messages(in: $0) } ?? [] }

    /// Closes the deleted messages, so that a narrow window goes back to the list. Nothing else opens in their
    /// place, also not after Undo: an opened message counts as read.
    func deselect(_ deleted: [MessageKey], hidden: Set<MessageKey>) -> (() -> Void)? {
        for reading in readings.values {
            if let key = reading.key, deleted.contains(key) { reading.key = nil }
        }
        return nil
    }
}
