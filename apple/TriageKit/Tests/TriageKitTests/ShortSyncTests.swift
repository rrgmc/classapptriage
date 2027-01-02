import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

/// The sync without the contents of messages, and a sync that is stopped in the middle.
@MainActor
@Suite struct ShortSyncTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()
    private let clock = InventedClock()

    private func services() -> TriageServices {
        workspace.services(server, tokenStore: MemoryTokenStore(InventedServer.signedIn), clock: clock)
    }

    /// An app whose lists are loaded, and that leaves out the contents.
    private func startShort() async throws -> TriageServices {
        let app = services()
        app.sync.loadsContents = false
        await app.startAndSync()
        _ = try await app.store.takeNewNotable(from: app.library.inboxes)
        return app
    }

    private func takeNews(_ app: TriageServices) async throws -> [String] {
        await app.library.reload()
        return try await app.store.takeNewNotable(from: app.library.inboxes).map(\.message.summary)
    }

    @Test func aShortSyncLoadsTheListsAndNoContents() async throws {
        let app = try await startShort()
        #expect(app.sync.problem == nil && app.sync.lastSuccess != nil)
        #expect(app.library.inboxes.allSatisfy { !$0.important.isEmpty })
        server.update { $0.addNewMessage(summary: "Um") }
        await app.syncNow()
        #expect(try await takeNews(app) == ["Um"])
        #expect(server.openedMessages.isEmpty)
    }

    @Test func aShortSyncSendsOnlyWhatIsDue() async throws {
        let app = try await startShort()
        try await app.changes.add(.read, to: [key(1002)])
        try await app.changes.add(.deleted, to: [key(1001)])
        await app.syncNow()
        #expect(server.receivedChanges == [.init(inboxID: firstInbox, messageIDs: [1002], status: "READ")])
        clock.advance(by: ChangeDelivery.deletionHold)
        await app.syncNow()
        #expect(server.receivedChanges.map(\.status) == ["READ", "DELETED"])
    }

    @Test func theContentsComeWhenTheyAreWantedAgain() async throws {
        let app = try await startShort()
        app.sync.loadsContents = true
        await app.syncNow()
        #expect(!server.openedMessages.isEmpty)
    }

    @Test func aRunningSyncFollowsTheWish() async throws {
        let app = try await startShort()
        server.behavior.requestsUntilStall = 0
        app.sync.sync()
        try await until { server.stalledRequests == 1 }
        // The person opens the app during a short sync, and leaves while the contents are loaded.
        app.sync.loadsContents = true
        // The five pages of the lists and three messages.
        server.behavior.requestsUntilStall = 8
        try await until { server.openedMessages.count == 3 && server.stalledRequests == 1 }
        app.sync.loadsContents = false
        server.behavior.requestsUntilStall = nil
        await app.sync.waitUntilDone()
        #expect(server.openedMessages.count == 4)
        #expect(app.sync.problem == nil)
    }

    /// The first request sends a change. Then come the inboxes, and the five pages of their lists.
    @Test(arguments: 0...6) func aSyncCanBeStoppedAtEveryRequest(_ request: Int) async throws {
        let app = try await startShort()
        var reports = 0
        app.sync.afterSync { _ in reports += 1 }
        server.update {
            $0.addNewMessage(summary: "Um")
            $0.addNewMessage(summary: "Two", inboxID: secondInbox)
        }
        try await app.changes.add(.read, to: [key(1002)])
        server.behavior.requestsUntilStall = request
        app.sync.sync()
        try await until { server.stalledRequests == 1 }

        app.sync.cancel()
        #expect(!app.sync.isSyncing)
        // It does not wait for the server.
        await app.sync.waitUntilDone()
        #expect(reports == 0)
        let early = try await takeNews(app)

        // What was under way arrives, as after the system let the app go on.
        server.behavior.requestsUntilStall = nil
        await app.syncNow()
        #expect(reports == 1 && app.sync.problem == nil)
        #expect(Set(early + (try await takeNews(app))) == ["Um", "Two"])
        #expect(early.count < 2)
        #expect(try await takeNews(app).isEmpty)
        #expect(server.receivedChanges == [.init(inboxID: firstInbox, messageIDs: [1002], status: "READ")])
        #expect(app.library.waitingChanges == 0)
        #expect(app.library.message(key(1002))?.isRead == true)
    }

    @Test func aChangeWhoseRequestEndedWithTheAppIsSentAtTheNextStart() async throws {
        let app = try await startShort()
        try await app.changes.add(.read, to: [key(1002)])
        // The app ends before this request arrives.
        server.behavior.unreachableOperations = ["updateRecipientInBatch"]
        server.behavior.requestsUntilStall = 0
        app.sync.sync()
        try await until { server.stalledRequests == 1 }
        app.sync.cancel()
        server.behavior.unreachableOperations = []
        server.behavior.requestsUntilStall = nil
        let next = services()
        await next.startAndSync()
        #expect(server.receivedChanges.count == 1)
        #expect(next.library.waitingChanges == 0)
    }

    @Test func aSyncStartsRightAfterOneWasStopped() async throws {
        let app = try await startShort()
        server.behavior.requestsUntilStall = 0
        app.sync.sync()
        try await until { server.stalledRequests == 1 }
        app.sync.cancel()
        server.behavior.requestsUntilStall = nil
        server.update { $0.addNewMessage(summary: "Um") }
        app.sync.sync()
        #expect(app.sync.isSyncing)
        await app.sync.waitUntilDone()
        #expect(!app.sync.isSyncing)
        #expect(try await takeNews(app) == ["Um"])
    }

    @Test func theAppCanStartWithoutASync() async throws {
        let app = services()
        await app.start(syncing: false)
        #expect(app.account.state == .signedIn && app.library.isLoaded)
        #expect(!app.sync.isSyncing && server.operations.isEmpty)
    }
}
