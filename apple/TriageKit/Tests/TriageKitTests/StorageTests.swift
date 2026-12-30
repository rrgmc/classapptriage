import ClassApp
import Foundation
import Testing

@testable import TriageKit

@Suite struct StorageTests {
    private let workspace = Workspace()
    private let inbox = ViewerEntity(id: firstInbox, fullname: "Inbox")

    private func store(_ parts: [SchemaPart] = Schema.parts) -> MailStore {
        MailStore(folder: workspace.folder, parts: parts)
    }

    private func save(_ ids: [Int], unread: Set<Int>? = [], in store: MailStore) async throws {
        let mark = try await store.beginSync()
        try await store.save(
            LoadedMessages(
                messages: ids.map { message($0) }, hasMore: false, unread: unread.map { UnreadLookup(ids: $0) }),
            inboxID: firstInbox, since: mark)
    }

    // MARK: - Migrations

    @Test func migrationsKeepTheData() async throws {
        let first = store()
        try await first.saveInboxes([inbox])
        try await save([1, 2], unread: [2], in: first)
        try await first.add(.read, to: [key(2)], sendAfter: .now)

        // A later version of the app changes one part and brings another one.
        let messages = SchemaPart(
            name: "messages", migrations: SchemaPart.messages.migrations + ["ALTER TABLE message ADD COLUMN note TEXT"])
        let another = SchemaPart(name: "another", migrations: ["CREATE TABLE another (id INTEGER PRIMARY KEY)"])
        let second = store([.account, messages, .changes, another])
        #expect(try await second.inboxes().first?.messages.map(\.message.id) == [1, 2])
        #expect(try await second.waitingChanges().map(\.message) == [key(2)])
        #expect(try await second.version(of: "messages") == messages.migrations.count)
        #expect(try await second.version(of: "another") == 1)
        #expect(try await second.version(of: "changes") == SchemaPart.changes.migrations.count)
        try await second.run("INSERT INTO another VALUES (1)")
        try await second.run("UPDATE message SET note = 'x'")
    }

    @Test func aFailedMigrationChangesNothing() async throws {
        let first = store()
        try await first.saveInboxes([inbox])
        let broken = SchemaPart(name: "extra", migrations: ["CREATE TABLE extra (id INTEGER); INSERT INTO nowhere VALUES (1)"])
        let second = store(Schema.parts + [broken])
        await #expect(throws: StorageError.self) { try await second.inboxes() }

        let third = store()
        #expect(try await third.inboxes().count == 1)
        #expect(try await third.tables().contains("extra") == false)
    }

    @Test func aFileOfALaterVersionIsReplaced() async throws {
        let later = store([.account, .messages, .changes, SchemaPart(name: "account", migrations: ["", "", ""])])
        try await later.saveInboxes([inbox])
        #expect(try await store().inboxes().isEmpty)
    }

    @Test func aDamagedFileIsReplaced() async throws {
        try FileManager.default.createDirectory(at: workspace.folder, withIntermediateDirectories: true)
        try Data(repeating: 7, count: 5000).write(to: workspace.folder.appending(path: "mail.sqlite"))
        let store = store()
        try await store.saveInboxes([inbox])
        #expect(try await store.inboxes().count == 1)
    }

    @Test func backupsLeaveTheFolderOut() async throws {
        try await store().saveInboxes([inbox])
        let values = try workspace.folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    // MARK: - Messages

    @Test func aSyncRemovesWhatTheServerNoLongerLists() async throws {
        let store = store()
        try await store.saveInboxes([inbox])
        try await save([1, 2, 3], in: store)
        for id in 1...3 { try await store.save(MessageDetail(id: id), for: key(id)) }
        try await save([4, 3, 1], in: store)
        #expect(try await store.inboxes().first?.messages.map(\.message.id) == [4, 3, 1])
        #expect(try await store.inboxes().first?.messages.map(\.hasDetail) == [false, true, true])
        #expect(try await store.detail(of: key(2)) == nil)
    }

    @Test func anInboxThatIsGoneTakesItsMessagesAlong() async throws {
        let store = store()
        try await store.saveInboxes([inbox, ViewerEntity(id: secondInbox)])
        try await save([1], in: store)
        try await store.save(MessageDetail(id: 1), for: key(1))
        try await store.add(.read, to: [key(1)], sendAfter: .now)
        #expect(try await store.saveInboxes([ViewerEntity(id: secondInbox)]) == [firstInbox])
        #expect(try await store.inboxes().map(\.inbox.id) == [secondInbox])
        #expect(try await store.detail(of: key(1)) == nil)
        #expect(try await store.waitingChanges().isEmpty)
    }

    @Test func theReadStateStaysWhenItCannotBeLookedUp() async throws {
        let store = store()
        try await store.saveInboxes([inbox])
        try await save([1, 2], unread: [1], in: store)
        try await save([3, 1, 2], unread: nil, in: store)
        #expect(try await store.inboxes().first?.messages.map(\.unread) == [nil, true, false])
    }

    @Test func nothingIsSavedForAnInboxThatIsNotStored() async throws {
        let store = store()
        try await save([1], in: store)
        try await store.save(MessageDetail(id: 1), for: key(1))
        #expect(try await store.inboxes().isEmpty)
        #expect(try await store.detail(of: key(1)) == nil)
    }

    @Test func onlyReadMessagesAreFetchedAhead() async throws {
        let store = store()
        try await store.saveInboxes([inbox])
        try await save([1, 2, 3, 4, 5], unread: [1, 2], in: store)
        try await store.save(MessageDetail(id: 3), for: key(3))
        // The server still has message 1 as unread, and the person made message 4 unread again.
        try await store.add(.read, to: [key(1)], sendAfter: .now)
        try await store.add(.unread, to: [key(4)], sendAfter: .now)
        #expect(try await store.messagesToFetchAhead(inboxID: firstInbox, limit: 10) == [key(5)])

        // Nothing is known about message 6.
        try await save([6, 5], unread: nil, in: store)
        #expect(try await store.messagesToFetchAhead(inboxID: firstInbox, limit: 10) == [key(5)])
    }

    // MARK: - The queue of changes

    @Test func changesSurviveARestartInTheirOrder() async throws {
        let first = store()
        let later = Date(timeIntervalSinceNow: 30)
        try await first.add(.read, to: [key(1), key(2)], sendAfter: .now)
        try await first.add(.deleted, to: [key(1)], sendAfter: later)
        let waiting = try await store().waitingChanges()
        #expect(waiting.map(\.message.messageID) == [1, 2, 1])
        #expect(waiting.map(\.kind) == [.read, .read, .deleted])
        #expect(abs(waiting[2].sendAfter.timeIntervalSince(later)) < 0.001)
    }

    @Test func theSameChangeIsNotAddedTwice() async throws {
        let store = store()
        #expect(try await store.add(.read, to: [key(1)], sendAfter: .now).count == 1)
        #expect(try await store.add(.read, to: [key(1), key(2)], sendAfter: .now).map(\.message) == [key(2)])
        #expect(try await store.add(.unread, to: [key(1)], sendAfter: .now).count == 1)
        #expect(try await store.add(.read, to: [key(1)], sendAfter: .now).count == 1)
    }

    @Test func aSentChangeWinsUntilALaterSyncIsSaved() async throws {
        let store = store()
        try await store.saveInboxes([inbox])
        try await save([1], unread: [1], in: store)
        let added = try await store.add(.read, to: [key(1)], sendAfter: .now)

        // This sync asked the server before the change was sent, so it brings the old state.
        let early = try await store.beginSync()
        try await store.markSent(added.map(\.id))
        #expect(try await store.waitingChanges().isEmpty)
        let old = LoadedMessages(messages: [message(1)], hasMore: false, unread: UnreadLookup(ids: [1]))
        try await store.save(old, inboxID: firstInbox, since: early)
        #expect(try await isRead(1, in: store) == true)

        // The next one contains the change, and later the server decides again.
        try await save([1], unread: [], in: store)
        #expect(try await isRead(1, in: store) == true)
        try await save([1], unread: [1], in: store)
        #expect(try await isRead(1, in: store) == false)
    }

    @Test func aRemovedChangeShowsTheServersStateAgain() async throws {
        let store = store()
        try await store.saveInboxes([inbox])
        try await save([1], unread: [1], in: store)
        let added = try await store.add(.deleted, to: [key(1)], sendAfter: .distantFuture)
        #expect(try await isRead(1, in: store) == nil)
        try await store.remove(added.map(\.id))
        #expect(try await isRead(1, in: store) == false)
    }

    private func isRead(_ id: Int, in store: MailStore) async throws -> Bool? {
        guard let inbox = try await store.inboxes().first else { return nil }
        return merge(inbox.messages, with: inbox.changes, inboxID: firstInbox).first { $0.message.id == id }?.isRead
    }
}

extension MailStore {
    func version(of part: String) throws -> Int { try Schema.version(of: part, in: database()) }
    func run(_ sql: String) throws { try database().execute(sql) }
    func tables() throws -> [String] {
        try database().query("SELECT name FROM sqlite_master WHERE type = 'table'") { $0.text(0) }
    }
}
