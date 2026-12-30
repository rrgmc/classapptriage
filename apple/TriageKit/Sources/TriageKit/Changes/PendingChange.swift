import ClassApp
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

/// The changes that wait to be sent. They survive a restart. ``MailStore`` implements it.
public protocol ChangeQueue: Sendable {
    /// Adds a change for each message and returns the added ones. A message whose last change is
    /// already of this kind is left out.
    @discardableResult
    func add(_ kind: ChangeKind, to messages: [MessageKey], sendAfter: Date) async throws -> [PendingChange]

    /// The changes that were not sent yet, in the order in which they were made.
    func waitingChanges() async throws -> [PendingChange]

    /// Records that the server accepted the changes.
    func markSent(_ ids: [PendingChange.ID]) async throws

    /// Forgets the changes, so that the server's state shows again: after Undo, or when the server
    /// rejected them.
    func remove(_ ids: [PendingChange.ID]) async throws
}

/// Sends the waiting changes. A sync calls it before it asks for the messages.
///
/// It throws only an error that also stops the sync, such as an expired session or no connection.
public protocol ChangeSender: Sendable {
    func sendWaitingChanges(of queue: any ChangeQueue, with client: ClassAppClient) async throws
}
