import Foundation

extension InboxContents {
    /// The messages that a notification may show: Important, unread, and not sent from this inbox.
    public var notable: [ListedMessage] { important.filter { $0.isRead == false && !$0.isSent } }
}

extension SchemaPart {
    /// Which messages the notifications have already dealt with.
    static let notices = SchemaPart(
        name: "notices",
        migrations: [
            """
            CREATE TABLE notice_inbox (
              inbox_id INTEGER PRIMARY KEY REFERENCES inbox (id) ON DELETE CASCADE,
              -- The date of the oldest message at the last check.
              oldest REAL
            );
            CREATE TABLE notice_message (
              inbox_id INTEGER NOT NULL REFERENCES notice_inbox (inbox_id) ON DELETE CASCADE,
              id INTEGER NOT NULL,
              PRIMARY KEY (inbox_id, id)
            ) WITHOUT ROWID;
            """
        ])
}

extension MailStore {
    /// The messages to notify now, oldest first. Each message is considered only once, also after a
    /// restart, so call this after every sync, also while notifications are off.
    ///
    /// These are never in the result:
    /// - The messages of an inbox that was loaded for the first time.
    /// - Messages that are older than the loaded ones were, such as those of "Load Older Messages".
    /// - A message that was already here, and that became unread or Important later.
    ///
    /// A message whose read state is unknown waits for the next call.
    @discardableResult
    public func takeNewNotable(from inboxes: [InboxContents]) throws -> [ListedMessage] {
        let database = try database()
        return try database.transaction { try findNewNotable(in: inboxes, database) }
    }

    /// What ``takeNewNotable(from:)`` would return now. The messages do not count as considered yet.
    ///
    /// Notify them first, and take them then. The system can stop the app in between: it then notifies them again,
    /// and loses none.
    public func newNotable(from inboxes: [InboxContents]) throws -> [ListedMessage] {
        struct OnlyLooking: Error {}
        let database = try database()
        var result: [ListedMessage] = []
        do {
            try database.transaction {
                result = try findNewNotable(in: inboxes, database)
                // Takes back what it recorded.
                throw OnlyLooking()
            }
        } catch is OnlyLooking {}
        return result
    }

    private func findNewNotable(in inboxes: [InboxContents], _ database: SQLiteDatabase) throws -> [ListedMessage] {
        var result: [ListedMessage] = []
        for inbox in inboxes where inbox.lastSync != nil {
            let id = SQLiteValue.integer(inbox.id)
            // The person may have logged out since the messages were read.
            if try database.query("SELECT 1 FROM inbox WHERE id = ?", [id], read: { _ in }).isEmpty { continue }
            let last = try database.query("SELECT oldest FROM notice_inbox WHERE inbox_id = ?", [id]) { $0.date(0) }
            let isFirst = last.isEmpty
            let oldest = last.first ?? nil
            let known = Set(
                try database.query("SELECT id FROM notice_message WHERE inbox_id = ?", [id]) { $0.int(0) })

            let messages = inbox.important + inbox.routine
            let nextOldest = messages.compactMap(\.date).min() ?? oldest
            try database.execute(
                "INSERT INTO notice_inbox VALUES (?1, ?2) ON CONFLICT (inbox_id) DO UPDATE SET oldest = ?2",
                [id, nextOldest.map { .real($0.timeIntervalSinceReferenceDate) } ?? .null])

            let notable = Set(inbox.notable.map(\.key))
            for message in messages where !known.contains(message.key.messageID) {
                let isOlder = message.date.flatMap { date in oldest.map { date < $0 } } ?? false
                let mayShow = !isFirst && !isOlder
                if mayShow, message.isRead == nil { continue }
                try database.execute(
                    "INSERT INTO notice_message VALUES (?, ?)", [id, .integer(message.key.messageID)])
                if mayShow, notable.contains(message.key) { result.append(message) }
            }
        }
        return result.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
    }
}
