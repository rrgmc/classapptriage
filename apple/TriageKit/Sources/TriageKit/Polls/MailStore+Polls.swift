import ClassApp
import Foundation

extension SchemaPart {
    static let polls = SchemaPart(
        name: "polls",
        migrations: [
            """
            -- The polls of a message, as one list.
            CREATE TABLE message_polls (
              inbox_id INTEGER NOT NULL,
              id INTEGER NOT NULL,
              json BLOB NOT NULL,
              PRIMARY KEY (inbox_id, id),
              FOREIGN KEY (inbox_id, id) REFERENCES message (inbox_id, id) ON DELETE CASCADE
            );
            """
        ])
}

extension MailStore {
    /// The stored polls of a message, or nil when they were never loaded.
    public func polls(of key: MessageKey) throws -> [Poll]? {
        try database().query(
            "SELECT json FROM message_polls WHERE inbox_id = ? AND id = ?",
            [.integer(key.inboxID), .integer(key.messageID)]
        ) { Self.decode([Poll].self, $0.data(0)) }.first ?? nil
    }

    /// Stores the polls of a message. Nothing happens when the message itself is no longer stored.
    public func save(_ polls: [Poll], of key: MessageKey) throws {
        try database().execute(
            """
            INSERT INTO message_polls (inbox_id, id, json)
            SELECT inbox_id, id, ?3 FROM message WHERE inbox_id = ?1 AND id = ?2
            ON CONFLICT (inbox_id, id) DO UPDATE SET json = excluded.json
            """,
            [.integer(key.inboxID), .integer(key.messageID), .blob(try Self.encode(polls))])
    }
}
