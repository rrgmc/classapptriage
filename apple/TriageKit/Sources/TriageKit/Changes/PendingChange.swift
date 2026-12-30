import Foundation

/// What a change does to a message.
public enum ChangeKind: String, Hashable, Sendable, Codable, CaseIterable {
    case read
    case unread
    case deleted
}

/// A change that the person made and that the server may not have yet.
public struct PendingChange: Hashable, Sendable, Identifiable {
    /// Grows with each change, so it is also the order in which they are sent.
    public var id: Int
    public var message: MessageKey
    public var kind: ChangeKind
    public var created: Date
    /// When the change may be sent. A deletion is held for a while, so that Undo works.
    public var sendAfter: Date
    /// The server accepted the change. It stays in the queue until a sync that started later is saved,
    /// because an earlier one may still bring the state from before the change.
    public var isSent: Bool

    public init(
        id: Int, message: MessageKey, kind: ChangeKind, created: Date, sendAfter: Date, isSent: Bool = false
    ) {
        self.id = id
        self.message = message
        self.kind = kind
        self.created = created
        self.sendAfter = sendAfter
        self.isSent = isSent
    }
}
