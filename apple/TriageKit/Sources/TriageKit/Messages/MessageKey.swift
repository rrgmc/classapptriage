/// Names a message. The same message can be in two inboxes, each with a state of its own.
public struct MessageKey: Hashable, Sendable, Codable {
    public var inboxID: Int
    public var messageID: Int

    public init(inboxID: Int, messageID: Int) {
        self.inboxID = inboxID
        self.messageID = messageID
    }
}
