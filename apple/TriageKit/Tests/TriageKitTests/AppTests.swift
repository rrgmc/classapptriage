import ClassApp
import ClassAppTriage
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

/// The parts of the app together, with the invented server.
@MainActor
@Suite struct AppTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()
    private let tokens = MemoryTokenStore(InventedServer.signedIn)

    private func messages(_ app: TriageServices, _ inbox: Int = firstInbox) -> [ListedMessage] {
        app.library.inbox(inbox).map { $0.important + $0.routine } ?? []
    }

    /// Starts the app and lets the session expire.
    private func startAndExpire(_ app: TriageServices) async {
        await app.startAndSync()
        server.behavior.isSessionExpired = true
        await app.syncNow()
        #expect(app.account.state == .expired)
    }

    // MARK: - Sync

    @Test func aSyncLoadsAndSplitsEveryInbox() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        #expect(app.sync.problem == nil)
        #expect(app.library.inboxes.map(\.id) == InventedContent.inboxIDs)
        let inbox = try #require(app.library.inbox(firstInbox))
        #expect(inbox.important.contains { $0.key == key(1001) })
        #expect(inbox.routine.first?.triage.rule != nil)
        #expect(inbox.unreadCount(in: .important) == 3)
        #expect(inbox.unreadCount(in: .routine) == 2)
        #expect(app.account.account?.fullname == "Ana Exemplo")
    }

    @Test func noUnreadMessageIsFetchedAhead() async throws {
        let unread = Set(server.content { $0.messages.filter(\.isUnread).map(\.id) })
        #expect(!unread.isEmpty)
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        await app.syncNow()
        #expect(!server.openedMessages.isEmpty)
        #expect(unread.isDisjoint(with: server.openedMessages))
        #expect(Set(server.openedMessages).count == server.openedMessages.count)
    }

    @Test func aMessageThatTheServerNoLongerListsDisappears() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        #expect(app.library.message(key(1007))?.hasDetail == true)
        server.update { $0.delete(id: 1007, inboxID: firstInbox) }
        await app.syncNow()
        #expect(app.library.message(key(1007)) == nil)
        #expect(try await app.store.detail(of: key(1007)) == nil)
    }

    @Test func aSyncReportsNewMessages() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        var reports: [SyncReport] = []
        app.sync.afterSync { reports.append($0) }
        await app.startAndSync()
        #expect(reports.last?.firstLoadedInboxes == Set(InventedContent.inboxIDs))
        server.update { $0.addNewMessage(summary: "Novidade") }
        await app.syncNow()
        #expect(reports.last?.firstLoadedInboxes == [])
        #expect(reports.last?.newMessages.count == 1)
        #expect(app.library.inbox(firstInbox)?.important.first?.message.summary == "Novidade")
    }

    @Test func olderMessagesAreLoadedOnRequest() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        app.settings.messagesToLoad = 50
        await app.startAndSync()
        #expect(messages(app).count == 50)
        #expect(app.library.inbox(firstInbox)?.hasMore == true)
        await app.loadOlderMessages(inboxID: firstInbox)
        await app.sync.waitUntilDone()
        await app.library.reload()
        #expect(messages(app).count == 72)
        #expect(app.library.inbox(firstInbox)?.hasMore == false)
        // They stay with the next sync.
        await app.syncNow()
        #expect(messages(app).count == 72)
    }

    @Test func aFailedSyncKeepsTheMessages() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        let before = messages(app).count
        server.behavior.isOffline = true
        await app.syncNow()
        #expect(app.sync.problem == .noConnection)
        #expect(messages(app).count == before)
        #expect(app.account.state == .signedIn)
    }

    @Test func aSyncStartsWhenTheConnectionComesBack() async throws {
        server.behavior.isOffline = true
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        #expect(app.library.inboxes.isEmpty)
        while app.sync.isOnline { await Task.yield() }
        server.behavior.isOffline = false
        while !app.sync.isOnline { await Task.yield() }
        await app.sync.waitUntilDone()
        await app.library.reload()
        #expect(app.library.inboxes.count == 2)
    }

    // MARK: - Reading

    @Test func openingAMessageMarksItAsReadOnThisDevice() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        #expect(app.library.message(key(1002))?.isRead == false)
        let reader = app.makeReader()
        reader.open(key(1002))
        await reader.waitUntilDone()
        await app.library.reload()
        #expect(reader.phase == .shown)
        #expect(reader.body.parts.count == 3)
        #expect(app.library.message(key(1002))?.isRead == true)
        #expect(try await app.store.waitingChanges().map(\.kind) == [.read])
        // Nothing sends it yet, so the server does not know.
        #expect(server.content { $0.message(1002, inboxID: firstInbox)?.isUnread } == true)

        // A message that is made unread while it is open stays unread.
        try await app.store.add(.unread, to: [key(1002)], sendAfter: .now)
        reader.open(key(1002))
        await reader.waitUntilDone()
        await app.library.reload()
        #expect(app.library.message(key(1002))?.isRead == false)
    }

    @Test func withoutAConnectionOnlyLoadedMessagesOpen() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        server.behavior.isOffline = true

        let reader = app.makeReader()
        reader.open(key(1006))
        await reader.waitUntilDone()
        #expect(reader.phase == .shown)

        reader.open(key(1001))
        await reader.waitUntilDone()
        #expect(reader.phase == .unavailable(.noConnection))
        #expect(reader.listed?.message.summary.isEmpty == false)
        await app.library.reload()
        // The person did not see it, so it stays unread.
        #expect(app.library.message(key(1001))?.isRead == false)

        server.behavior.isOffline = false
        reader.retry()
        await reader.waitUntilDone()
        #expect(reader.phase == .shown)
    }

    @Test func theMessagesAreThereAfterARestartWithoutAConnection() async throws {
        let first = workspace.services(server, tokenStore: tokens)
        await first.startAndSync()
        server.behavior.isOffline = true
        let second = workspace.services(server, tokenStore: tokens)
        await second.startAndSync()
        #expect(messages(second) == messages(first))
        #expect(second.library.message(key(1006))?.hasDetail == true)
    }

    // MARK: - Files

    @Test func anOpenedFileStaysOnTheDevice() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        let detail = try await #require(app.account.client).message(id: 1002, entityID: firstInbox)
        let address = try #require(detail.medias.first?.displayURI.flatMap(URL.init(string:)))
        let file = RemoteFile(url: address, name: "../a/b:c.pdf", owner: .message(key(1002)))
        #expect(app.files.cachedURL(of: file) == nil)
        let url = try await app.files.url(of: file)
        #expect(url.lastPathComponent == "-a-b-c.pdf")
        #expect(try Data(contentsOf: url).starts(with: Data("%PDF".utf8)))

        server.behavior.isOffline = true
        #expect(try await app.files.url(of: file) == url)
        let other = RemoteFile(url: file.url.appending(path: "x"), name: "x", owner: file.owner)
        await #expect(throws: FileCacheError.notLoaded) { try await app.files.url(of: other) }

        // The files go with their message.
        server.behavior.isOffline = false
        server.update { $0.delete(id: 1002, inboxID: firstInbox) }
        await app.syncNow()
        #expect(app.files.cachedURL(of: file) == nil)
    }

    @Test func onlySafeAddressesAreLoaded() async throws {
        let files = FileCache(folder: workspace.folder, session: InventedServer.session)
        func load(_ address: String) async throws -> URL {
            try await files.url(of: RemoteFile(url: URL(string: address)!, name: "", owner: .people))
        }
        await #expect(throws: FileCacheError.notAllowed) { try await load("file:///etc/hosts") }
        await #expect(throws: FileCacheError.notAllowed) { try await load("http://example.com/a.png") }
        await #expect(throws: FileCacheError.notAllowed) { try await load("data:text/plain,abc") }
        let url = try await load("data:image/png;base64,QUJD")
        #expect(try Data(contentsOf: url) == Data("ABC".utf8))
        #expect(url.lastPathComponent == "file")
    }

    // MARK: - Session

    @Test func signingInWithAPassword() async throws {
        let tokens = MemoryTokenStore()
        let app = workspace.services(server, tokenStore: tokens)
        await app.start()
        #expect(app.account.state == .signedOut)
        await app.account.signIn(login: "ana@example.com", password: "wrong")
        #expect(app.account.problem == .server("Senha incorreta"))
        #expect(app.account.state == .signedOut)
        await app.account.signIn(login: " ana@example.com ", password: "secret")
        #expect(app.account.state == .signedIn)
        #expect(app.settings.lastLogin == "ana@example.com")
        #expect(tokens.load()?.accessToken == "invented-token")
        await app.sync.waitUntilDone()
        await app.library.reload()
        #expect(app.library.inboxes.count == 2)
    }

    @Test func signingInWithACode() async throws {
        let app = workspace.services(server, tokenStore: MemoryTokenStore())
        await app.start()
        await app.account.signIn(login: "code@example.com", password: "secret")
        #expect(app.account.state == .needsCode(.email("code@example.com"), keepsMessages: false))
        #expect(!app.account.state.showsMessages)
        await app.account.submit(code: "wrong")
        #expect(app.account.problem == .server("Código inválido"))
        await app.account.resendCode()
        #expect(app.account.didResendCode)
        #expect(server.operations.count { $0 == "sendCode" } == 2)
        app.account.startOver()
        #expect(app.account.state == .signedOut)
        await app.account.signIn(login: "code@example.com", password: "secret")
        await app.account.submit(code: " a1 b2 ")
        #expect(app.account.state == .signedIn)
    }

    @Test func signingInWithoutAConnection() async throws {
        server.behavior.isOffline = true
        let app = workspace.services(server, tokenStore: MemoryTokenStore())
        await app.start()
        await app.account.signIn(login: "ana@example.com", password: "secret")
        #expect(app.account.problem == .noConnection)
        #expect(!app.account.isWorking)
    }

    @Test func anExpiredSessionKeepsEverythingButTheToken() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        try await app.store.add(.read, to: [key(1001)], sendAfter: .now)
        let before = messages(app).count
        app.settings.lastLogin = "ana@example.com"

        server.behavior.isSessionExpired = true
        await app.syncNow()
        #expect(app.account.state == .expired)
        #expect(app.sync.problem == .sessionExpired)
        #expect(messages(app).count == before)
        while tokens.load() != nil { await Task.yield() }

        // It is the same after a restart.
        let second = workspace.services(server, tokenStore: tokens)
        await second.startAndSync()
        #expect(second.account.state == .expired)
        #expect(messages(second).count == before)
        #expect(second.library.waitingChanges == 1)
        #expect(second.settings.lastLogin == "ana@example.com")

        // The same person signs in again, this time with a code.
        await second.account.signIn(login: "code@example.com", password: "secret")
        #expect(second.account.state.showsMessages)
        await second.account.submit(code: "1")
        #expect(second.account.state == .signedIn)
        #expect(second.library.waitingChanges == 1)
        #expect(messages(second).count == before)
    }

    @Test func anotherAccountReplacesTheMessagesAfterAWarning() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await startAndExpire(app)
        try await app.store.add(.read, to: [key(1001)], sendAfter: .now)

        await app.account.signIn(login: "other@example.com", password: "secret")
        #expect(app.account.replacement?.waitingChanges == 1)
        #expect(app.account.state == .expired)
        await app.account.answerReplacement(false)
        #expect(app.account.state == .expired)
        #expect(try await app.store.waitingChanges().count == 1)

        await app.account.signIn(login: "other@example.com", password: "secret")
        await app.account.answerReplacement(true)
        #expect(app.account.state == .signedIn)
        #expect(app.account.account?.login == "other@example.com")
        #expect(try await app.store.waitingChanges().isEmpty)
    }

    @Test func loggingOutDeletesEverythingButTheRules() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        let rules = TriageConfig(routine: [TriageRule(name: "all", summaryContains: ["a"])])
        try app.rules.save(rules)
        app.settings.lastLogin = "ana@example.com"
        app.settings.selectedMailbox = Mailbox(inboxID: firstInbox, kind: .routine)
        app.settings.checkInterval = .oneHour
        try await app.store.add(.deleted, to: [key(1001)], sendAfter: .now)
        let picture = RemoteFile(
            url: URL(string: "data:image/png;base64,QUJD")!, name: "a.png", owner: .message(key(1001)))
        _ = try await app.files.url(of: picture)

        try await app.signOut()
        #expect(app.account.state == .signedOut)
        #expect(app.library.inboxes.isEmpty)
        #expect(tokens.load() == nil)
        #expect(try await app.store.account() == nil)
        #expect(try await app.store.waitingChanges().isEmpty)
        #expect(app.files.cachedURL(of: picture) == nil)
        #expect(app.settings.lastLogin.isEmpty)
        #expect(app.settings.selectedMailbox == nil)

        let files = FileManager.default.enumerator(at: workspace.folder, includingPropertiesForKeys: nil)
        let names = (files?.allObjects as? [URL] ?? []).map(\.lastPathComponent)
        #expect(!names.contains("Files"))

        // The rules and the settings that are not about the account stay.
        let next = workspace.services(server, tokenStore: tokens)
        await next.start()
        #expect(next.account.state == .signedOut)
        #expect(next.rules.config == rules)
        #expect(next.settings.checkInterval == .oneHour)
    }

    @Test func loggingOutDuringASyncLeavesNothingBehind() async throws {
        server.behavior.delay = .milliseconds(20)
        let app = workspace.services(server, tokenStore: tokens)
        await app.start()
        try await Task.sleep(for: .milliseconds(90))
        #expect(app.sync.isSyncing)
        try await app.signOut()
        #expect(!app.sync.isSyncing)
        #expect(try await app.store.inboxes().isEmpty)
        #expect(try await app.store.account() == nil)
    }

    // MARK: - Rules

    @Test func newRulesSplitTheMessagesAgain() async throws {
        let app = workspace.services(server, tokenStore: tokens)
        await app.startAndSync()
        #expect(app.rules.config == .default)
        try app.rules.save(TriageConfig(routine: [TriageRule(name: "all", senders: ["a", "e"])]))
        while app.library.inbox(firstInbox)?.important.isEmpty == false { await Task.yield() }
        #expect(app.library.inbox(firstInbox)?.routine.count == 72)
    }

    @Test func aRulesFileThatCannotBeReadGivesTheDefaults() throws {
        let folder = workspace.folder.appending(path: "Rules")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{\"importnat\": []}".utf8).write(to: folder.appending(path: "rules.json"))
        #expect(RulesStore(folder: folder).config == .default)
    }

    // MARK: - The seam for sending changes

    @Test func waitingChangesAreSentBeforeTheMessagesAreLoaded() async throws {
        struct Sender: ChangeSender {
            func sendWaitingChanges(of queue: any ChangeQueue, with client: ClassAppClient) async throws {
                for change in try await queue.waitingChanges() {
                    try await client.setMessagesStatus(
                        entityID: change.message.inboxID, ids: [change.message.messageID],
                        status: change.kind == .read ? .read : .deleted)
                    try await queue.markSent([change.id])
                }
            }
        }
        let app = workspace.services(server, tokenStore: tokens, changeSender: Sender())
        await app.startAndSync()
        try await app.store.add(.read, to: [key(1001)], sendAfter: .now)
        try await app.store.add(.deleted, to: [key(1002)], sendAfter: .now)
        await app.syncNow()
        #expect(app.library.message(key(1001))?.isRead == true)
        #expect(app.library.message(key(1002)) == nil)
        #expect(server.content { $0.message(1001, inboxID: firstInbox)?.isUnread } == false)
        #expect(app.library.waitingChanges == 0)
    }
}
