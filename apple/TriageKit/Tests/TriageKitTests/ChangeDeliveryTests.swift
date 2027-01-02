import ClassApp
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

/// Sending the queue of changes to the invented server. No test waits for time to pass.
@MainActor
@Suite struct ChangeDeliveryTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()
    private let tokens = MemoryTokenStore(InventedServer.signedIn)
    private let clock = InventedClock()

    private func start() async -> TriageServices {
        let app = workspace.services(server, tokenStore: tokens, clock: clock)
        await app.startAndSync()
        return app
    }

    private func received(_ status: String, _ ids: [Int], _ inbox: Int = firstInbox) -> InventedServer.ReceivedChange {
        InventedServer.ReceivedChange(inboxID: inbox, messageIDs: ids, status: status)
    }

    /// The ids of the messages that the server lists as unread.
    private func unreadOnServer() -> Set<Int> {
        Set(server.content { $0.messages.filter { $0.isUnread && $0.inboxID == firstInbox }.map(\.id) })
    }

    private func isDeletedOnServer(_ id: Int) -> Bool {
        server.content { $0.message(id, inboxID: firstInbox)?.isDeleted } == true
    }

    // MARK: - When changes are sent

    @Test func aChangeIsSentSoonAfterItWasMade() async throws {
        let app = await start()
        try await app.changes.add(.read, to: [key(1001)])
        try await app.changes.add(.read, to: [key(1002)])
        try await until { clock.nextWakeUp == ChangeDelivery.joiningTime }
        #expect(server.receivedChanges.isEmpty)
        clock.advance(by: ChangeDelivery.joiningTime)
        try await until { try await app.store.waitingChanges().isEmpty }
        #expect(server.receivedChanges == [received("READ", [1001, 1002])])
        await app.library.reload()
        #expect(app.library.waitingChanges == 0)
        #expect(app.library.message(key(1001))?.isRead == true)
    }

    @Test func aDeletionIsSentWhenItsHoldEnds() async throws {
        let app = await start()
        try await app.changes.add(.deleted, to: [key(1001)])
        await app.library.reload()
        #expect(app.library.message(key(1001)) == nil)

        // Neither a sync nor another change sends it early.
        clock.advance(by: 20)
        await app.syncNow()
        try await app.changes.add(.read, to: [key(1002)])
        try await until { clock.nextWakeUp == 1 }
        clock.advance(by: 1)
        try await until { try await app.store.waitingChanges().map(\.kind) == [.deleted] }
        #expect(server.receivedChanges == [received("READ", [1002])])

        try await until { clock.nextWakeUp == 10 }
        clock.advance(by: 10)
        try await until { try await app.store.waitingChanges().isEmpty }
        #expect(isDeletedOnServer(1001))
        await app.syncNow()
        #expect(app.library.message(key(1001)) == nil)
    }

    @Test func changesAreSentBeforeTheMessagesAreLoaded() async throws {
        let app = await start()
        let before = server.operations.count
        try await app.changes.add(.read, to: [key(1001)])
        try await app.changes.add(.unread, to: [key(1006)])
        await app.syncNow()
        #expect(
            server.operations.dropFirst(before).prefix(3)
                == ["updateRecipientInBatch", "updateRecipientInBatch", "ViewerQuery"])
        #expect(app.library.message(key(1001))?.isRead == true)
        #expect(app.library.message(key(1006))?.isRead == false)
        #expect(unreadOnServer().contains(1006) && !unreadOnServer().contains(1001))
    }

    @Test func onlyTheLastOfReadAndUnreadIsSent() async throws {
        let app = await start()
        try await app.changes.add(.read, to: [key(1001)])
        try await app.changes.add(.unread, to: [key(1001)])
        try await app.changes.add(.read, to: [key(1001)])
        await app.library.reload()
        #expect(app.library.waitingChanges == 1)
        await app.syncNow()
        #expect(server.receivedChanges == [received("READ", [1001])])
        #expect(try await app.store.waitingChanges().isEmpty)
    }

    @Test func aSecondRunWaitsForTheFirst() async throws {
        let app = await start()
        server.behavior.delay = .milliseconds(20)
        try await app.changes.add(.read, to: [key(1001)])
        let client = try #require(app.account.client)
        async let first: Void = app.changes.sendDueChanges(with: client)
        async let second: Void = app.changes.sendDueChanges(with: client)
        async let third: Void = app.changes.sendDueChanges(with: client)
        _ = try await (first, second, third)
        #expect(server.receivedChanges == [received("READ", [1001])])
    }

    // MARK: - Problems

    @Test func aConnectionThatIsLostInTheMiddleKeepsTheRest() async throws {
        server.update { content in for _ in 0..<70 { content.addNewMessage(summary: "Rotina") } }
        let app = await start()
        let keys = try #require(app.library.inbox(firstInbox)).routine.prefix(70).map(\.key)
        server.behavior.changesUntilOffline = 1
        try await app.changes.add(.read, to: keys)
        await app.syncNow()
        #expect(app.sync.problem == .noConnection)
        #expect(app.changes.problem == .noConnection)
        #expect(server.receivedChanges == [received("READ", keys.prefix(50).map(\.messageID))])
        #expect(try await app.store.waitingChanges().map(\.message) == Array(keys.dropFirst(50)))
        #expect(app.library.waitingChanges == 20)
        #expect(app.library.message(keys[69])?.isRead == true)

        // It tries again by itself, first soon and then later.
        try await until { clock.nextWakeUp == ChangeDelivery.retryTimes[0] }
        clock.advance(by: ChangeDelivery.retryTimes[0])
        try await until { clock.nextWakeUp == ChangeDelivery.retryTimes[1] }
        server.behavior.isOffline = false
        clock.advance(by: ChangeDelivery.retryTimes[1])
        try await until { try await app.store.waitingChanges().isEmpty }
        #expect(server.receivedChanges.map(\.messageIDs.count) == [50, 20])
        try await until { app.changes.problem == nil }
        // It now knows that the server can be reached, so it also loads the messages.
        try await until { app.sync.problem == nil }
        await app.sync.waitUntilDone()
    }

    @Test func changesWaitWithoutAConnection() async throws {
        let app = await start()
        server.behavior.isOffline = true
        try await until { !app.sync.isOnline }
        try await app.changes.add(.read, to: [key(1001)])
        try await app.changes.add(.deleted, to: [key(1002)])
        clock.advance(by: 60)
        await app.library.reload()
        #expect(app.library.waitingChanges == 2)
        #expect(app.library.message(key(1002)) == nil)
        #expect(server.receivedChanges.isEmpty)

        server.behavior.isOffline = false
        try await until { app.library.waitingChanges == 0 }
        #expect(server.receivedChanges == [received("READ", [1001]), received("DELETED", [1002])])
        await app.sync.waitUntilDone()
    }

    @Test func aFaultyAnswerIsNoRejection() async throws {
        let app = await start()
        server.behavior.hasFaultyChanges = true
        server.update { $0.addNewMessage(summary: "Novidade") }
        try await app.changes.add(.read, to: [key(1001)])
        await app.syncNow()
        // The messages are loaded all the same.
        #expect(app.sync.problem == nil)
        #expect(app.library.inbox(firstInbox)?.important.first?.message.summary == "Novidade")
        #expect(app.changes.problem == .unexpectedAnswer)
        #expect(app.changes.rejection == nil)
        #expect(app.library.waitingChanges == 1)

        server.behavior.hasFaultyChanges = false
        await app.syncNow()
        #expect(app.changes.problem == nil)
        #expect(app.library.waitingChanges == 0)
    }

    @Test func aRejectedChangeShowsTheServersStateAgain() async throws {
        let app = await start()
        server.behavior.rejectedMessages = [1002]
        try await app.changes.add(.read, to: [key(1001), key(1002), key(1004)])
        var rejected: [Int] = []
        app.changes.onEvent { event in
            if case .rejected(let changes) = event { rejected += changes.map(\.message.messageID) }
        }
        await app.syncNow()
        // The other messages of the same request are not lost.
        #expect(app.library.message(key(1001))?.isRead == true)
        #expect(app.library.message(key(1002))?.isRead == false)
        #expect(app.library.message(key(1004))?.isRead == true)
        #expect(!unreadOnServer().contains(1001) && !unreadOnServer().contains(1004))
        #expect(rejected == [1002])
        #expect(try await app.store.waitingChanges().isEmpty)
        #expect(app.sync.problem == nil && app.changes.problem == nil)
        #expect(app.changes.rejection == RejectedChanges(count: 1, message: "Mensagem rejeitada pelo servidor inventado"))
        app.changes.dismissRejection()
        #expect(app.changes.rejection == nil)
    }

    @Test func aRejectedDeletionBringsTheMessageBack() async throws {
        let app = await start()
        server.behavior.rejectsChanges = true
        try await app.changes.add(.deleted, to: [key(1001)])
        clock.advance(by: 30)
        await app.syncNow()
        #expect(app.library.message(key(1001)) != nil)
        #expect(app.changes.rejection?.count == 1)
        #expect(server.operations.count { $0 == "createMessageStatusInBatch" } == 1)
    }

    @Test func aServerThatRejectsEverythingGetsFewRequests() async throws {
        let app = await start()
        server.behavior.rejectsChanges = true
        let keys = try #require(app.library.inbox(firstInbox)).routine.prefix(40).map(\.key)
        try await app.changes.add(.unread, to: keys)
        await app.syncNow()
        #expect(app.changes.rejection?.count == 40)
        #expect(server.operations.count { $0 == "updateRecipientInBatch" } == 3)
        #expect(try await app.store.waitingChanges().isEmpty)
    }

    @Test func anExpiredSessionKeepsTheChanges() async throws {
        let app = await start()
        server.behavior.isSessionExpired = true
        try await app.changes.add(.read, to: [key(1001)])
        // This time the change finds out, not a sync.
        try await until { clock.nextWakeUp == ChangeDelivery.joiningTime }
        clock.advance(by: ChangeDelivery.joiningTime)
        try await until { app.account.state == .expired }
        await app.library.reload()
        #expect(app.library.waitingChanges == 1)
        #expect(app.changes.rejection == nil)

        await app.account.signIn(login: "ana@example.com", password: "secret")
        try await until { app.library.waitingChanges == 0 }
        #expect(server.receivedChanges == [received("READ", [1001])])
        await app.sync.waitUntilDone()
    }

    @Test func aCanceledSyncStillRecordsWhatTheServerAccepted() async throws {
        let app = await start()
        server.behavior.delay = .milliseconds(30)
        try await app.changes.add(.read, to: [key(1001)])
        app.sync.sync()
        try await until { !app.changes.inFlight.isEmpty }
        await app.sync.stop()
        // The request goes on without the sync.
        try await until { try await app.store.waitingChanges().isEmpty }
        #expect(server.receivedChanges == [received("READ", [1001])])
    }

    // MARK: - Restart

    @Test func heldAndDueDeletionsSurviveARestart() async throws {
        let first = await start()
        server.behavior.isOffline = true
        try await until { !first.sync.isOnline }
        try await first.changes.add(.deleted, to: [key(1001)])
        clock.advance(by: 20)
        try await first.changes.add(.deleted, to: [key(1002)])
        await first.sync.stop()
        clock.advance(by: 15)
        server.behavior.isOffline = false

        let second = workspace.services(server, tokenStore: tokens, clock: clock)
        await second.startAndSync()
        #expect(isDeletedOnServer(1001))
        #expect(!isDeletedOnServer(1002))
        #expect(second.library.message(key(1002)) == nil)
        #expect(second.library.waitingChanges == 1)
        try await until { clock.nextWakeUp == 16 }
        clock.advance(by: 16)
        try await until { isDeletedOnServer(1002) }
    }

    // MARK: - Before the system stops the app

    @Test func theLastChangesAreSentBeforeTheAppIsStopped() async throws {
        let app = await start()
        try await app.changes.add(.deleted, to: [key(1001)])
        try await app.changes.add(.read, to: [key(1002)])
        let sending = Task { await app.changes.sendWaitingChanges() }
        for wait in [ChangeDelivery.joiningTime, ChangeDelivery.deletionHold] {
            try await until { clock.nextWakeUp == wait }
            clock.advance(by: wait)
        }
        await sending.value
        // The timer wakes up at the same moment, and still each change is sent once.
        #expect(server.receivedChanges == [received("READ", [1002]), received("DELETED", [1001])])
        #expect(try await app.store.waitingChanges().isEmpty)
    }

    @Test func nobodyWaitsForChangesThatCannotBeSentNow() async throws {
        let app = await start()
        // Without a change, there is nothing to wait for.
        await app.changes.sendWaitingChanges()
        server.behavior.hasFaultyChanges = true
        try await app.changes.add(.read, to: [key(1001)])
        clock.advance(by: ChangeDelivery.joiningTime)
        await app.changes.sendWaitingChanges()
        #expect(app.changes.problem == .unexpectedAnswer)
        server.behavior.isOffline = true
        try await until { !app.sync.isOnline }
        await app.changes.sendWaitingChanges()
        #expect(try await app.store.waitingChanges().count == 1)
    }

    @Test func aHeldDeletionStaysWhenTheTimeIsOver() async throws {
        let app = await start()
        try await app.changes.add(.deleted, to: [key(1001)])
        let sending = Task { await app.changes.sendWaitingChanges() }
        try await until { clock.nextWakeUp == ChangeDelivery.deletionHold + ChangeDelivery.joiningTime }
        sending.cancel()
        await sending.value
        #expect(server.receivedChanges.isEmpty)
        #expect(try await app.store.waitingChanges().map(\.kind) == [.deleted])
    }

    // MARK: - Taking changes back

    @Test func aHeldDeletionIsTakenBack() async throws {
        let app = await start()
        let added = try await app.changes.add(.deleted, to: [key(1001), key(1002)])
        let ids = Set(added.map(\.id))
        #expect(try await app.changes.withdraw(ids) == ids)
        clock.advance(by: 60)
        await app.syncNow()
        #expect(app.library.message(key(1001)) != nil)
        #expect(server.receivedChanges.isEmpty)
        // Nothing is left to take back.
        #expect(try await app.changes.withdraw(ids).isEmpty)
    }

    @Test func aDeletionThatIsBeingSentCannotBeTakenBack() async throws {
        let app = await start()
        server.behavior.delay = .milliseconds(30)
        let ids = Set(try await app.changes.add(.deleted, to: [key(1001)]).map(\.id))
        clock.advance(by: 30)
        let client = try #require(app.account.client)
        async let sending: Void = app.changes.sendDueChanges(with: client)
        try await until { !app.changes.inFlight.isEmpty }
        #expect(try await app.changes.withdraw(ids).isEmpty)
        try await sending
        #expect(isDeletedOnServer(1001))
    }

    @Test func aDeletionThatDidNotReachTheServerIsTakenBack() async throws {
        let app = await start()
        server.behavior.isOffline = true
        try await until { !app.sync.isOnline }
        let ids = Set(try await app.changes.add(.deleted, to: [key(1001)]).map(\.id))
        clock.advance(by: 600)
        await app.syncNow()
        #expect(app.library.message(key(1001)) == nil)
        #expect(try await app.changes.withdraw(ids) == ids)
        await app.library.reload()
        #expect(app.library.message(key(1001)) != nil)
    }

    @Test func loggingOutWhileAChangeIsSentLeavesNothingBehind() async throws {
        let app = await start()
        server.behavior.delay = .seconds(20)
        try await app.changes.add(.read, to: [key(1001)])
        app.sync.sync()
        try await until { !app.changes.inFlight.isEmpty }
        try await app.signOut()
        #expect(app.changes.inFlight.isEmpty)
        #expect(!app.sync.isSyncing)
        #expect(try await app.store.waitingChanges().isEmpty)
        #expect(try await app.store.account() == nil)
    }
}
