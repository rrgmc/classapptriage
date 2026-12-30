import ClassApp
import Foundation

extension SchemaPart {
    static let moments = SchemaPart(
        name: "moments",
        migrations: [
            """
            -- The first moments of an inbox, as one list.
            CREATE TABLE moments_feed (
              inbox_id INTEGER PRIMARY KEY REFERENCES inbox (id) ON DELETE CASCADE,
              json BLOB NOT NULL
            );
            """
        ])
}

extension MailStore {
    /// The stored moments of an inbox, newest first, or nil when they were never loaded.
    public func moments(inboxID: Int) throws -> [Moment]? {
        try database().query("SELECT json FROM moments_feed WHERE inbox_id = ?", [.integer(inboxID)]) {
            Self.decode([Moment].self, $0.data(0))
        }.first ?? nil
    }

    /// Replaces the stored moments of an inbox. Nothing happens when the inbox is no longer stored.
    public func save(_ moments: [Moment], inboxID: Int) throws {
        try database().execute(
            """
            INSERT INTO moments_feed (inbox_id, json) SELECT id, ?2 FROM inbox WHERE id = ?1
            ON CONFLICT (inbox_id) DO UPDATE SET json = excluded.json
            """,
            [.integer(inboxID), .blob(try Self.encode(moments))])
    }
}
