import ClassApp
import Foundation
import os

/// The account that the stored messages belong to.
public struct StoredAccount: Hashable, Sendable, Codable {
    public var userID: Int
    public var fullname: String
    /// The email address or phone number that the person signed in with.
    public var login: String

    public init(userID: Int, fullname: String = "", login: String) {
        self.userID = userID
        self.fullname = fullname
        self.login = login
    }
}

/// An inbox as it is stored.
public struct StoredInbox: Hashable, Sendable {
    public var inbox: ViewerEntity
    /// Whether the server has older messages than the stored ones.
    public var hasMore: Bool
    /// When the messages were last loaded, or nil when they never were.
    public var lastSync: Date?
    /// In the order of the server.
    public var messages: [StoredMessage]
    /// The changes of this inbox that the server's state does not contain yet.
    public var changes: [PendingChange]
}

/// Which messages the server lists as unread.
public struct UnreadLookup: Hashable, Sendable {
    public var ids: Set<Int>
    /// The date of the oldest one that was looked up when there are more, or nil when these are all.
    public var oldest: Date?

    public init(ids: Set<Int>, oldest: Date? = nil) {
        self.ids = ids
        self.oldest = oldest
    }

    /// Whether the message is unread, or nil when it is older than what was looked up.
    public func isUnread(_ message: Message) -> Bool? {
        if ids.contains(message.id) { return true }
        guard let oldest else { return false }
        guard let date = message.sentAt ?? message.created, date > oldest else { return nil }
        return false
    }
}

/// The messages that a sync loaded for one inbox.
public struct LoadedMessages: Sendable {
    public var messages: [Message]
    public var hasMore: Bool
    /// Nil when the unread messages could not be looked up. The stored state is then kept.
    public var unread: UnreadLookup?

    public init(messages: [Message], hasMore: Bool, unread: UnreadLookup?) {
        self.messages = messages
        self.hasMore = hasMore
        self.unread = unread
    }
}

/// What the server's state must be compared with: see ``MailStore/beginSync()``.
public struct SyncMark: Sendable {
    let sentChanges: [PendingChange.ID]
}

/// Keeps the account's inboxes and messages and the queue of changes on the device, in one SQLite file.
///
/// The file opens at the first use, outside the main actor. A file that is damaged, or that a later
/// version of the app wrote, is replaced by an empty one, because the server has the messages.
public actor MailStore {
    private let folder: URL
    private let parts: [SchemaPart]
    private var openDatabase: SQLiteDatabase?
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]
    private static let logger = Logger(subsystem: "com.rrgmc.classapptriage", category: "storage")

    /// Keeps the database in `folder`, which is created when it does not exist.
    public init(folder: URL) {
        self.init(folder: folder, parts: Schema.parts)
    }

    init(folder: URL, parts: [SchemaPart]) {
        self.folder = folder
        self.parts = parts
    }

    private var file: URL { folder.appending(path: "mail.sqlite") }

    func database() throws -> SQLiteDatabase {
        if let openDatabase { return openDatabase }
        try makePrivateFolder(at: folder)
        let database: SQLiteDatabase
        do {
            database = try openFile()
        } catch let error as StorageError where error.needsNewFile {
            Self.logger.error("The database is replaced by an empty one")
            try removeFiles()
            database = try openFile()
        }
        openDatabase = database
        return database
    }

    private func openFile() throws -> SQLiteDatabase {
        let database = try SQLiteDatabase(path: file.path(percentEncoded: false))
        try Schema.migrate(database, parts: parts)
        return database
    }

    private func removeFiles() throws {
        for suffix in ["", "-wal", "-shm"] {
            let url = folder.appending(path: "mail.sqlite" + suffix)
            if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Deletes the account, its messages and the waiting changes.
    public func eraseAll() throws {
        openDatabase = nil
        try removeFiles()
        notify()
    }

    // MARK: - News

    /// Says each time that something in the store has changed. News that arrive while the listener is
    /// busy are joined into one.
    public func updates() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeListener(id) }
        }
        return stream
    }

    private func removeListener(_ id: UUID) { listeners[id] = nil }

    func notify() {
        for listener in listeners.values { listener.yield() }
    }

    // MARK: - Account and inboxes

    public func account() throws -> StoredAccount? {
        try database().query("SELECT json FROM account") { Self.decode(StoredAccount.self, $0.data(0)) }.first ?? nil
    }

    public func save(_ account: StoredAccount) throws {
        try database().execute(
            "INSERT INTO account VALUES (1, ?) ON CONFLICT (only_one) DO UPDATE SET json = excluded.json",
            [.blob(try Self.encode(account))])
        notify()
    }

    /// Replaces the list of inboxes. The messages of an inbox that is gone are deleted. The ids of
    /// those inboxes are returned.
    @discardableResult
    public func saveInboxes(_ inboxes: [ViewerEntity]) throws -> Set<Int> {
        let database = try database()
        let removed: Set<Int> = try database.transaction {
            let old = Set(try database.query("SELECT id FROM inbox") { $0.int(0) })
            let removed = old.subtracting(inboxes.map(\.id))
            for id in removed {
                try database.execute("DELETE FROM inbox WHERE id = ?", [.integer(id)])
                try database.execute("DELETE FROM change WHERE inbox_id = ?", [.integer(id)])
            }
            for (position, inbox) in inboxes.enumerated() {
                try database.execute(
                    """
                    INSERT INTO inbox (id, position, json) VALUES (?, ?, ?)
                    ON CONFLICT (id) DO UPDATE SET position = excluded.position, json = excluded.json
                    """,
                    [.integer(inbox.id), .integer(position), .blob(try Self.encode(inbox))])
            }
            return removed
        }
        notify()
        return removed
    }

    /// Every inbox with its messages.
    public func inboxes() throws -> [StoredInbox] {
        let database = try database()
        let changes = Dictionary(grouping: try changes(where: "1"), by: \.message.inboxID)
        var inboxes = try database.query(
            "SELECT json, has_more, last_sync FROM inbox ORDER BY position"
        ) { row in
            Self.decode(ViewerEntity.self, row.data(0)).map { inbox in
                StoredInbox(
                    inbox: inbox, hasMore: row.flag(1) ?? false, lastSync: row.date(2), messages: [], changes: [])
            }
        }.compactMap { $0 }
        for index in inboxes.indices {
            let id = inboxes[index].inbox.id
            inboxes[index].changes = changes[id] ?? []
            inboxes[index].messages = try storedMessages(inboxID: id)
        }
        return inboxes
    }

    private func storedMessages(inboxID: Int) throws -> [StoredMessage] {
        try database().query(
            """
            SELECT m.json, m.unread, d.id IS NOT NULL FROM message m
            LEFT JOIN message_detail d ON d.inbox_id = m.inbox_id AND d.id = m.id
            WHERE m.inbox_id = ? ORDER BY m.position
            """, [.integer(inboxID)]
        ) { row in
            Self.decode(Message.self, row.data(0)).map { message in
                StoredMessage(message: message, unread: row.flag(1), hasDetail: row.flag(2) ?? false)
            }
        }.compactMap { $0 }
    }

    /// How many messages a sync loads for an inbox, or nil for the number in the settings.
    public func wantedMessages(inboxID: Int) throws -> Int? {
        try database().query("SELECT wanted FROM inbox WHERE id = ? AND wanted IS NOT NULL", [.integer(inboxID)]) {
            $0.int(0)
        }.first
    }

    public func setWantedMessages(_ count: Int?, inboxID: Int) throws {
        try database().execute(
            "UPDATE inbox SET wanted = ? WHERE id = ?", [count.map { .integer($0) } ?? .null, .integer(inboxID)])
    }

    /// Goes back to the number in the settings for every inbox.
    public func forgetWantedMessages() throws {
        try database().execute("UPDATE inbox SET wanted = NULL")
    }

    // MARK: - Messages

    /// Call this before asking the server for messages, and pass the result to
    /// ``save(_:inboxID:since:)``. The answer then contains the changes that were sent before.
    public func beginSync() throws -> SyncMark {
        SyncMark(sentChanges: try changes(where: "sent = 1").map(\.id))
    }

    /// Replaces the messages of an inbox with what the server lists now. A message that it no longer
    /// lists is deleted with its contents. The result says which ones are new and which are gone.
    @discardableResult
    public func save(
        _ loaded: LoadedMessages, inboxID: Int, since mark: SyncMark
    ) throws -> (added: [Int], removed: [Int]) {
        let database = try database()
        let result: (added: [Int], removed: [Int]) = try database.transaction {
            let known = try database.query("SELECT 1 FROM inbox WHERE id = ?", [.integer(inboxID)]) { $0.int(0) }
            // The person logged out, or the inbox is gone, while the server was answering.
            if known.isEmpty { return ([], []) }

            let old = Set(
                try database.query("SELECT id FROM message WHERE inbox_id = ?", [.integer(inboxID)]) { $0.int(0) })
            var seen: Set<Int> = []
            // A message that arrives between two pages moves another one into both.
            let messages = loaded.messages.filter { seen.insert($0.id).inserted }
            let removed = old.subtracting(seen)
            for id in removed {
                try database.execute(
                    "DELETE FROM message WHERE inbox_id = ? AND id = ?", [.integer(inboxID), .integer(id)])
            }
            for (position, message) in messages.enumerated() {
                try database.execute(
                    """
                    INSERT INTO message (inbox_id, id, position, json, unread) VALUES (?1, ?2, ?3, ?4, ?5)
                    ON CONFLICT (inbox_id, id) DO UPDATE SET position = ?3, json = ?4,
                      unread = CASE WHEN ?6 THEN ?5 ELSE unread END
                    """,
                    [
                        .integer(inboxID), .integer(message.id), .integer(position),
                        .blob(try Self.encode(message)), .flag(loaded.unread?.isUnread(message)),
                        .flag(loaded.unread != nil),
                    ])
            }
            try database.execute(
                "UPDATE inbox SET has_more = ?, last_sync = ? WHERE id = ?",
                [.flag(loaded.hasMore), .real(Date().timeIntervalSinceReferenceDate), .integer(inboxID)])
            // What the server said is now part of the messages, so these changes did their job.
            for id in mark.sentChanges {
                try database.execute(
                    "DELETE FROM change WHERE id = ? AND inbox_id = ?", [.integer(id), .integer(inboxID)])
            }
            return (messages.map(\.id).filter { !old.contains($0) }, Array(removed))
        }
        notify()
        return result
    }

    /// The full message, or nil when it is not stored.
    public func detail(of key: MessageKey) throws -> MessageDetail? {
        try database().query(
            "SELECT json FROM message_detail WHERE inbox_id = ? AND id = ?",
            [.integer(key.inboxID), .integer(key.messageID)]
        ) { Self.decode(MessageDetail.self, $0.data(0)) }.first ?? nil
    }

    /// Stores a full message. Nothing happens when the message itself is no longer stored. With
    /// `announcing: false`, call ``announce()`` after the last one of a series.
    public func save(_ detail: MessageDetail, for key: MessageKey, announcing: Bool = true) throws {
        try database().execute(
            """
            INSERT INTO message_detail (inbox_id, id, json)
            SELECT inbox_id, id, ?3 FROM message WHERE inbox_id = ?1 AND id = ?2
            ON CONFLICT (inbox_id, id) DO UPDATE SET json = excluded.json
            """,
            [.integer(key.inboxID), .integer(key.messageID), .blob(try Self.encode(detail))])
        if announcing { notify() }
    }

    /// Tells the listeners about messages that were stored without it.
    public func announce() { notify() }

    /// The newest messages whose contents may be fetched before the person opens them.
    ///
    /// Only messages that the person has read are among them, for the server and with the waiting
    /// changes. Nobody has checked yet whether fetching a message marks it as read.
    public func messagesToFetchAhead(inboxID: Int, limit: Int) throws -> [MessageKey] {
        let stored = try storedMessages(inboxID: inboxID)
        let onServer = Set(
            merge(stored, with: [], inboxID: inboxID).filter { $0.isRead == true }.map(\.message.id))
        let changes = try changes(where: "inbox_id = ?", [.integer(inboxID)])
        return merge(stored, with: changes, inboxID: inboxID)
            .filter { $0.isRead == true && !$0.hasDetail && onServer.contains($0.message.id) }
            .prefix(limit)
            .map { MessageKey(inboxID: inboxID, messageID: $0.message.id) }
    }

    // MARK: - JSON

    static func encode(_ value: some Encodable) throws -> Data { try JSONEncoder().encode(value) }

    /// Nil when the data has another shape, such as after an update of the models. The next sync writes
    /// it again.
    static func decode<Value: Decodable>(_ type: Value.Type, _ data: Data) -> Value? {
        try? JSONDecoder().decode(type, from: data)
    }
}

/// Creates a folder that backups leave out.
func makePrivateFolder(at url: URL) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    var url = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
}
