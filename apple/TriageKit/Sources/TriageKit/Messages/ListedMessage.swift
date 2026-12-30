import ClassApp
import ClassAppTriage
import Foundation

/// A message as a list shows it.
public struct ListedMessage: Hashable, Sendable, Identifiable {
    public var key: MessageKey
    public var message: Message
    /// Nil when it is unknown.
    public var isRead: Bool?
    public var triage: TriageResult
    /// Whether the full message is on this device.
    public var hasDetail: Bool

    public var id: MessageKey { key }
    public var date: Date? { message.sentAt ?? message.created }
    /// Whether it was sent from this inbox.
    public var isSent: Bool { message.entity?.id == key.inboxID }
    /// Who sent it or, for a sent message, who received it.
    public var otherParty: String { (isSent ? message.toEntity?.fullname : message.entity?.fullname) ?? "" }
    /// The picture of the sender. The server sends none for the receiver.
    public var picture: RemoteFile? { isSent ? nil : message.entity.flatMap(RemoteFile.init(pictureOf:)) }
}

/// An inbox with its messages split by the rules.
public struct InboxContents: Hashable, Sendable, Identifiable {
    public var inbox: ViewerEntity
    public var important: [ListedMessage]
    public var routine: [ListedMessage]
    /// Whether the server has older messages than the loaded ones.
    public var hasMore: Bool
    /// When the messages were last loaded, or nil when they never were.
    public var lastSync: Date?

    public var id: Int { inbox.id }

    public func messages(in kind: MailboxKind) -> [ListedMessage] {
        switch kind {
        case .important: important
        case .routine: routine
        case .moments: []
        }
    }

    public func unreadCount(in kind: MailboxKind) -> Int { messages(in: kind).count { $0.isRead == false } }

    init(_ stored: StoredInbox, rules: TriageConfig) {
        inbox = stored.inbox
        hasMore = stored.hasMore
        lastSync = stored.lastSync
        let id = stored.inbox.id
        let listed = merge(stored.messages, with: stored.changes, inboxID: id).map {
            ListedMessage(
                key: MessageKey(inboxID: id, messageID: $0.message.id), message: $0.message, isRead: $0.isRead,
                triage: rules.classify($0.message), hasDetail: $0.hasDetail)
        }
        important = listed.filter { $0.triage.category == .important }
        routine = listed.filter { $0.triage.category == .routine }
    }
}

/// The age of a message in hours or days.
public enum MessageAge: Hashable, Sendable {
    case lessThanAnHour
    case hours(Int)
    case days(Int)

    public init(of date: Date, now: Date = .now) {
        let hours = Int(max(now.timeIntervalSince(date), 0) / 3600)
        self = hours < 1 ? .lessThanAnHour : hours < 24 ? .hours(hours) : .days(hours / 24)
    }
}

/// What a message carries that this app does not show.
public enum UnsupportedContent: Hashable, Sendable, CaseIterable {
    case poll
    case form
    case event
    case charge

    /// The unsupported parts of a message, from the counts of the list. `showsPolls` leaves the polls out.
    public static func of(_ message: Message, showsPolls: Bool = false) -> [UnsupportedContent] {
        var result: [UnsupportedContent] = []
        if message.surveysCount > 0, !showsPolls { result.append(.poll) }
        if message.formsCount > 0 { result.append(.form) }
        if message.commitmentsCount > 0 { result.append(.event) }
        if message.chargesCount > 0 { result.append(.charge) }
        return result
    }
}

/// Whom a message was sent to, for its "To:" line.
public struct MessageRecipients: Hashable, Sendable {
    public var names: String
    /// How many others received it.
    public var others: Int

    /// `toEntity` is only one of the recipients, so a received message shows the groups or the inbox.
    public init?(of message: MessageDetail, inbox: ViewerEntity) {
        if message.entity?.id == inbox.id || inbox.fullname.isEmpty {
            guard let name = message.toEntity?.fullname, !name.isEmpty else { return nil }
            names = name
        } else if !message.tags.isEmpty {
            names = message.tags.map(\.name).joined(separator: ", ")
            others = 0
            return
        } else {
            names = inbox.fullname
        }
        others = max(message.recipientsCount - 1, 0)
    }
}

/// The first letters of the first and the last word of a name, to stand in for a picture.
public func initials(of name: String) -> String {
    let words = name.split(whereSeparator: { " -.".contains($0) }).filter { $0.first?.isLetter == true || $0.first?.isNumber == true }
    guard let first = words.first?.first else { return "?" }
    guard words.count > 1, let last = words.last?.first else { return String(first).uppercased() }
    return "\(first)\(last)".uppercased()
}
