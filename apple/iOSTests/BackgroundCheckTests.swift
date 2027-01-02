import ClassAppTriage
import Foundation
import InventedClassApp
import Security
import Testing
import TriageKit
import os

@testable import ClassAppTriageiOS

/// Background checks of an app that iOS started without a screen: no test here has a window or views.
@MainActor @Suite(.serialized)
struct BackgroundCheckTests {
    private let app = TestApp()
    private var model: AppModel { app.model }
    private var services: TriageServices { model.services }
    private var center: InventedNotificationCenter { model.notifications.center as! InventedNotificationCenter }
    private var shown: [String] { center.shown.map(\.body) }

    private func scheduler(_ model: AppModel) throws -> InventedCheckScheduler {
        try #require(model.backgroundChecks?.scheduler as? InventedCheckScheduler)
    }

    /// Starts the app as iOS does for a check.
    private func launch(_ model: AppModel, permission: NotificationPermission = .allowed) throws {
        (model.notifications.center as! InventedNotificationCenter).currentPermission = permission
        model.backgroundChecks?.register()
        model.start()
    }

    /// Runs one check until its end, and returns whether it went well.
    @discardableResult
    private func check(_ model: AppModel) async throws -> Bool {
        let time = try scheduler(model).startCheck()
        try await until { time.success != nil }
        return time.success == true
    }

    /// An app whose first check has found the messages that were already there.
    private func launchAndCheck() async throws {
        try launch(model)
        #expect(try await check(model))
        #expect(center.posted.isEmpty)
    }

    @Test func aStartWithoutAScreenLoadsNothingByItself() async throws {
        try launch(model)
        try await until { services.account.state == .signedIn && services.library.isLoaded }
        try await Task.sleep(for: .milliseconds(100))
        #expect(app.server.operations.isEmpty)

        #expect(try await check(model))
        #expect(!services.library.inboxes.isEmpty)
        #expect(app.server.openedMessages.isEmpty, "a check never loads the content of a message")
        app.remove()
    }

    @Test func eachNewMessageIsNotifiedOnceOverSeveralChecks() async throws {
        try await launchAndCheck()
        let before = center.badge
        app.server.update {
            $0.addNewMessage(summary: "Um")
            $0.addNewMessage(summary: "Rotina: nada")
        }
        try await check(model)
        #expect(shown == ["Um"])
        #expect(center.badge == before + 1)
        app.server.update { $0.addNewMessage(summary: "Dois") }
        for _ in 0..<3 { try await check(model) }
        #expect(center.posted.map(\.body) == ["Um", "Dois"])
        #expect(center.badge == before + 2)

        // iOS ended the app, and starts it again for the next check.
        app.server.update { $0.addNewMessage(summary: "Três") }
        let next = app.restarted(after: 3600)
        try launch(next)
        try await check(next)
        #expect((next.notifications.center as? InventedNotificationCenter)?.posted.map(\.body) == ["Três"])
        #expect(app.server.openedMessages.isEmpty)
        app.remove()
    }

    @Test func aCheckThatIsStoppedEarlyLosesNothing() async throws {
        try await launchAndCheck()
        let second = InventedContent.inboxIDs[1]
        app.server.update {
            $0.addNewMessage(summary: "Um")
            $0.addNewMessage(summary: "Two", inboxID: second)
        }
        // The first inbox arrives: the account and three pages. The second one does not.
        app.server.behavior.requestsUntilStall = 4
        let time = try scheduler(model).startCheck()
        try await until { app.server.stalledRequests == 1 }
        #expect(time.success == nil)
        time.isOver()
        try await until { time.success != nil }
        #expect(time.success == false)
        #expect(app.server.stalledRequests <= 1, "it did not wait for the server")
        #expect(shown == ["Um"])
        #expect(try scheduler(model).requested != nil, "the next check was already asked for")

        app.server.behavior.requestsUntilStall = nil
        #expect(try await check(model))
        #expect(center.posted.map(\.body) == ["Um", "Two"])
        app.remove()
    }

    @Test func aCheckSendsWhatIsDue() async throws {
        try await launchAndCheck()
        try await services.changes.add(.deleted, to: [key(1001)])
        try await check(model)
        #expect(app.server.receivedChanges.isEmpty)
        app.clock.advance(by: ChangeDelivery.deletionHold)
        try await check(model)
        try await check(model)
        #expect(app.server.receivedChanges.map(\.messageIDs) == [[1001]])
        app.remove()
    }

    @Test func aCheckDropsASyncThatStoodStill() async throws {
        try await launchAndCheck()
        app.server.behavior.requestsUntilStall = 0
        services.sync.sync()
        try await until { app.server.stalledRequests == 1 }
        app.server.update { $0.addNewMessage(summary: "Um") }
        let time = try scheduler(model).startCheck()
        // The new sync waits for the server too, until it answers again.
        try await until { app.server.stalledRequests == 1 }
        app.server.behavior.requestsUntilStall = nil
        try await until { time.success != nil }
        #expect(time.success == true && shown == ["Um"])
        app.remove()
    }

    @Test func aMessageAfterAnUnfinishedFirstLoadIsNotified() async throws {
        try launch(model)
        model.personCame()
        // The account, five pages and two messages. The person leaves while the contents are loaded.
        app.server.behavior.requestsUntilStall = 8
        try await until { app.server.stalledRequests == 1 }
        model.personLeft()
        app.server.update { $0.addNewMessage(summary: "Um") }
        app.server.behavior.requestsUntilStall = nil
        let next = app.restarted(after: 3600)
        try launch(next)
        try await check(next)
        #expect((next.notifications.center as? InventedNotificationCenter)?.posted.map(\.body) == ["Um"])
        app.remove()
    }

    @Test func withoutAConnectionTheNextCheckFindsTheMessage() async throws {
        try await launchAndCheck()
        app.server.behavior.isOffline = true
        app.server.update { $0.addNewMessage(summary: "Um") }
        #expect(try await !check(model))
        #expect(center.posted.isEmpty)
        #expect(try scheduler(model).requested != nil)
        #expect(services.account.state == .signedIn)
        app.server.behavior.isOffline = false
        try await check(model)
        #expect(shown == ["Um"])
        #expect(app.server.openedMessages.isEmpty)
        app.remove()
    }

    @Test func anExpiredSessionEndsTheChecks() async throws {
        try await launchAndCheck()
        app.server.behavior.isSessionExpired = true
        #expect(try await !check(model))
        #expect(services.account.state == .expired)
        #expect(try scheduler(model).requested == nil)
        let count = app.server.operations.count
        try await check(model)
        #expect(app.server.operations.count == count)
        model.personLeft()
        #expect(try scheduler(model).requested == nil)

        await services.account.signIn(login: InventedServer.signedIn.login, password: "x")
        model.personLeft()
        #expect(try scheduler(model).requested != nil)
        await services.sync.waitUntilDone()
        app.remove()
    }

    @Test func nobodyIsSignedIn() async throws {
        let app = TestApp(signedIn: false)
        try launch(app.model)
        #expect(try await check(app.model))
        #expect(app.server.operations.isEmpty)
        #expect(try scheduler(app.model).requested == nil)
        app.model.personLeft()
        #expect(try scheduler(app.model).requested == nil)
        app.remove()
        self.app.remove()
    }

    @Test func thePersonTurnedTheChecksOff() async throws {
        try await launchAndCheck()
        model.personLeft()
        #expect(try scheduler(model).requested != nil)
        services.settings.checksInBackground = false
        let scheduler = try scheduler(model)
        try await until { scheduler.requested == nil }
        let count = app.server.operations.count
        // iOS may already have been starting one.
        try await check(model)
        #expect(app.server.operations.count == count && scheduler.requested == nil)
        model.personLeft()
        #expect(scheduler.requested == nil)
        app.remove()
    }

    @Test func aCheckIsAskedForWhenThePersonLeaves() async throws {
        try launch(model)
        model.personCame()
        try await until { services.sync.lastSuccess != nil }
        #expect(try scheduler(model).requests == 0)
        model.personLeft()
        let date = try #require(try scheduler(model).requested)
        #expect(abs(date.timeIntervalSinceNow - BackgroundChecks.pause) < 60)
        app.remove()
    }

    @Test func aPersonWhoOpensTheAppDuringACheckKeepsTheSync() async throws {
        try await launchAndCheck()
        app.server.behavior.requestsUntilStall = 2
        let time = try scheduler(model).startCheck()
        try await until { app.server.stalledRequests == 1 }
        model.personCame()
        time.isOver()
        try await until { time.success != nil }
        #expect(services.sync.isSyncing)
        app.server.behavior.requestsUntilStall = nil
        await services.sync.waitUntilDone()
        #expect(services.sync.problem == nil)
        #expect(!app.server.openedMessages.isEmpty, "the person wants to read without a connection")
        app.remove()
    }

    @Test func aCheckOpensNoMessage() async throws {
        try launch(model)
        model.personCame()
        try await until { services.sync.lastSuccess != nil }
        await services.sync.waitUntilDone()
        await services.library.reload()
        model.screen.followLibrary()
        app.server.behavior.isOffline = true
        // Unread, so it is not stored.
        model.screen.open(key(1002))
        await model.screen.reading?.reader.waitUntilDone()
        #expect(model.screen.reading?.reader.phase == .unavailable(.noConnection))
        model.personLeft()
        app.server.behavior.isOffline = false
        try await check(model)
        await model.screen.reading?.reader.waitUntilDone()
        #expect(!app.server.openedMessages.contains(1002), "nobody sees it, so it is still unread")
        model.personCame()
        try await until { model.screen.reading?.reader.phase == .shown }
        app.remove()
    }

    @Test func loggingOutEndsTheChecksAndTheBadge() async throws {
        try await launchAndCheck()
        app.server.update { $0.addNewMessage(summary: "Um") }
        try await check(model)
        #expect(center.badge > 0 && shown == ["Um"])
        model.personLeft()
        try await services.signOut()
        let scheduler = try scheduler(model)
        try await until { center.badge == 0 && center.shown.isEmpty && scheduler.requested == nil }
        app.remove()
    }

    @Test func aStartBeforeTheFirstUnlockWaits() async throws {
        let rules = TriageConfig(important: [], routine: [])
        let store = LockedTokenStore()
        var environment = app.environment
        environment.tokenStore = store
        let model = AppModel(environment: environment)
        // The app could not read the rules when it started.
        try services.rules.save(rules)
        try launch(model)
        let time = try scheduler(model).startCheck()
        try await until { store.reads > 0 }
        time.isOver()
        try await until { time.success != nil }
        #expect(time.success == false && model.services.account.state == .starting)
        #expect(app.server.operations.isEmpty)

        store.unlock()
        try await until { model.services.account.state == .signedIn }
        #expect(model.services.rules.config == rules)
        #expect(try await check(model))
        app.remove()
    }

    @Test func theDemoNeverChecks() async throws {
        let demo = DemoSession()
        #expect(demo.model.backgroundChecks == nil)
        demo.start()
        demo.model.personCame()
        demo.model.personLeft()
        await demo.stop()

        // A check that iOS starts while the demo is open, before the real app has started.
        model.backgroundChecks?.register()
        #expect(try await check(model))
        #expect(app.server.operations.isEmpty && services.account.state == .starting)
        #expect(try scheduler(model).requested == nil)
        app.remove()
    }

    @Test func theInfoPlistHasTheTask() throws {
        let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        #expect(identifiers == ["\(try #require(Bundle.main.bundleIdentifier)).check-messages"])
        #expect(Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] == ["fetch"])
    }
}

/// The Keychain of an iPhone that was not unlocked since its restart.
private final class LockedTokenStore: TokenStore {
    private let state = OSAllocatedUnfairLock(initialState: (isLocked: true, reads: 0))
    var reads: Int { state.withLock { $0.reads } }

    func unlock() { state.withLock { $0.isLocked = false } }

    func load() throws -> StoredSession? {
        let isLocked = state.withLock {
            $0.reads += 1
            return $0.isLocked
        }
        if isLocked { throw KeychainError(status: errSecInteractionNotAllowed) }
        return InventedServer.signedIn
    }

    func save(_ session: StoredSession) {}
    func clear() {}
}
