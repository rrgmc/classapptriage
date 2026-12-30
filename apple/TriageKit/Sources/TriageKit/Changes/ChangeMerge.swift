import ClassApp

/// A message with what the server says about it.
public struct StoredMessage: Hashable, Sendable {
    public var message: Message
    /// Whether the server lists it as unread, or nil when that is unknown.
    public var unread: Bool?
    /// Whether the full message is stored too.
    public var hasDetail: Bool

    public init(message: Message, unread: Bool? = nil, hasDetail: Bool = false) {
        self.message = message
        self.unread = unread
        self.hasDetail = hasDetail
    }
}

/// A message as the person sees it, with the waiting changes applied.
public struct MergedMessage: Hashable, Sendable {
    public var message: Message
    /// Nil when it is unknown.
    public var isRead: Bool?
    public var hasDetail: Bool

    public init(message: Message, isRead: Bool?, hasDetail: Bool) {
        self.message = message
        self.isRead = isRead
        self.hasDetail = hasDetail
    }
}

/// Whether the person has read a message, or nil when that is unknown.
///
/// The person's own change wins. A message sent from this inbox is read. Otherwise the server's folder
/// of unread messages decides: `status`, `statusText` and `unread` of a message are shared by every
/// guardian of a student.
public func readState(of message: Message, inboxID: Int, unread: Bool?, change: ChangeKind? = nil) -> Bool? {
    switch change {
    case .read: return true
    case .unread: return false
    case .deleted, nil: break
    }
    if inboxID != 0, message.entity?.id == inboxID { return true }
    return unread.map { !$0 }
}

/// Applies the person's changes to what the server says about the messages of an inbox. The last change
/// of a message wins, and a deleted message is left out.
public func merge(_ messages: [StoredMessage], with changes: [PendingChange], inboxID: Int) -> [MergedMessage] {
    var readChanges: [Int: ChangeKind] = [:]
    var deleted: Set<Int> = []
    for change in changes.sorted(by: { $0.id < $1.id }) where change.message.inboxID == inboxID {
        switch change.kind {
        case .read, .unread: readChanges[change.message.messageID] = change.kind
        case .deleted: deleted.insert(change.message.messageID)
        }
    }
    return messages.compactMap { stored in
        let id = stored.message.id
        if deleted.contains(id) { return nil }
        let isRead = readState(of: stored.message, inboxID: inboxID, unread: stored.unread, change: readChanges[id])
        return MergedMessage(message: stored.message, isRead: isRead, hasDetail: stored.hasDetail)
    }
}
