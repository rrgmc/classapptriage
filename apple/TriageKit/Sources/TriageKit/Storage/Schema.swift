/// The tables of one feature, with a version of their own. Features that are developed at the same
/// time then do not compete for the next version number.
///
/// The version is the number of migrations that ran. Never change a migration that `master` has: add
/// one to the end.
struct SchemaPart: Sendable {
    let name: String
    /// SQL scripts, from the first version to the last.
    let migrations: [String]
}

/// Every table of the database. A feature adds its part in a file of its own, and one line here.
enum Schema {
    static let parts: [SchemaPart] = [
        .account,
        .messages,
        .changes,
        .labels,
        .notices,
        .moments,
        .polls,
    ]

    /// Brings the tables up to date.
    static func migrate(_ database: SQLiteDatabase, parts: [SchemaPart] = parts) throws {
        try database.execute(
            "CREATE TABLE IF NOT EXISTS schema_version (part TEXT PRIMARY KEY, version INTEGER NOT NULL)")
        for part in parts {
            let version = try version(of: part.name, in: database)
            if version > part.migrations.count { throw StorageError.newerSchema(part: part.name) }
            for next in version..<part.migrations.count {
                try database.transaction {
                    try database.executeScript(part.migrations[next])
                    try database.execute(
                        "INSERT INTO schema_version VALUES (?, ?) ON CONFLICT (part) DO UPDATE SET version = excluded.version",
                        [.text(part.name), .integer(next + 1)])
                }
            }
        }
    }

    static func version(of part: String, in database: SQLiteDatabase) throws -> Int {
        try database.query("SELECT version FROM schema_version WHERE part = ?", [.text(part)]) { $0.int(0) }.first ?? 0
    }
}

extension SchemaPart {
    static let account = SchemaPart(
        name: "account",
        migrations: [
            """
            CREATE TABLE account (
              only_one INTEGER PRIMARY KEY CHECK (only_one = 1),
              json BLOB NOT NULL
            );
            CREATE TABLE inbox (
              id INTEGER PRIMARY KEY,
              position INTEGER NOT NULL,
              json BLOB NOT NULL,
              -- How many messages a sync loads, or NULL for the number in the settings.
              wanted INTEGER,
              has_more INTEGER NOT NULL DEFAULT 0,
              last_sync REAL
            );
            """
        ])

    static let messages = SchemaPart(
        name: "messages",
        migrations: [
            """
            CREATE TABLE message (
              inbox_id INTEGER NOT NULL REFERENCES inbox (id) ON DELETE CASCADE,
              id INTEGER NOT NULL,
              position INTEGER NOT NULL,
              json BLOB NOT NULL,
              -- What the server says: 1 is unread, 0 is read, and NULL is unknown.
              unread INTEGER,
              PRIMARY KEY (inbox_id, id)
            );
            CREATE TABLE message_detail (
              inbox_id INTEGER NOT NULL,
              id INTEGER NOT NULL,
              json BLOB NOT NULL,
              PRIMARY KEY (inbox_id, id),
              FOREIGN KEY (inbox_id, id) REFERENCES message (inbox_id, id) ON DELETE CASCADE
            );
            """
        ])
}
