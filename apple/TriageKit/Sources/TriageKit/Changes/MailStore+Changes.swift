import Foundation

extension SchemaPart {
    static let changes = SchemaPart(
        name: "changes",
        migrations: [
            """
            -- It has no reference to message: a change is still sent when the message is no longer loaded.
            CREATE TABLE change (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              inbox_id INTEGER NOT NULL,
              message_id INTEGER NOT NULL,
              kind TEXT NOT NULL,
              created REAL NOT NULL,
              send_after REAL NOT NULL,
              sent INTEGER NOT NULL DEFAULT 0
            );
            """
        ])
}

/// The queue of changes. ``ChangeDelivery`` sends them.
extension MailStore {
    /// Adds a change for each message and returns the added ones. A message whose last change is
    /// already of this kind is left out.
    @discardableResult
    public func add(_ kind: ChangeKind, to messages: [MessageKey], sendAfter: Date) throws -> [PendingChange] {
        let database = try database()
        let now = Date()
        let added: [PendingChange] = try database.transaction {
            var added: [PendingChange] = []
            for message in messages {
                let last = try database.query(
                    "SELECT kind FROM change WHERE inbox_id = ? AND message_id = ? ORDER BY id DESC LIMIT 1",
                    [.integer(message.inboxID), .integer(message.messageID)]
                ) { $0.text(0) }.first
                if last == kind.rawValue { continue }
                try database.execute(
                    "INSERT INTO change (inbox_id, message_id, kind, created, send_after) VALUES (?, ?, ?, ?, ?)",
                    [
                        .integer(message.inboxID), .integer(message.messageID), .text(kind.rawValue),
                        .real(now.timeIntervalSinceReferenceDate), .real(sendAfter.timeIntervalSinceReferenceDate),
                    ])
                added.append(
                    PendingChange(
                        id: database.lastInsertedID, message: message, kind: kind, created: now, sendAfter: sendAfter))
            }
            return added
        }
        if !added.isEmpty { notify() }
        return added
    }

    /// The changes that were not sent yet, in the order in which they were made.
    public func waitingChanges() throws -> [PendingChange] {
        try changes(where: "sent = 0")
    }

    /// Records that the server accepted the changes.
    func markSent(_ ids: [PendingChange.ID]) throws {
        let database = try database()
        try database.transaction {
            for id in ids { try database.execute("UPDATE change SET sent = 1 WHERE id = ?", [.integer(id)]) }
        }
        notify()
    }

    /// Forgets the changes that were not sent, so that the server's state shows again. It returns the ids
    /// of those that it found.
    @discardableResult
    func remove(_ ids: [PendingChange.ID]) throws -> Set<PendingChange.ID> {
        let database = try database()
        let waiting = Set(try waitingChanges().map(\.id)).intersection(ids)
        try database.transaction {
            for id in waiting { try database.execute("DELETE FROM change WHERE id = ?", [.integer(id)]) }
        }
        if !waiting.isEmpty { notify() }
        return waiting
    }

    /// Changes in the order in which they were made. `condition` is SQL.
    func changes(where condition: String, _ values: [SQLiteValue] = []) throws -> [PendingChange] {
        try database().query(
            "SELECT id, inbox_id, message_id, kind, created, send_after, sent FROM change WHERE \(condition) ORDER BY id",
            values
        ) { row in
            ChangeKind(rawValue: row.text(3)).map { kind in
                PendingChange(
                    id: row.int(0), message: MessageKey(inboxID: row.int(1), messageID: row.int(2)), kind: kind,
                    created: row.date(4) ?? .distantPast, sendAfter: row.date(5) ?? .distantPast,
                    isSent: row.flag(6) ?? false)
            }
        }.compactMap { $0 }
    }
}
