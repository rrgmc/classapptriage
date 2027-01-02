import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageiOS

/// The time that iOS gives, which ends when a test says so.
private final class InventedBackgroundTime: BackgroundTime {
    private var isOver: (@MainActor () -> Void)?
    var isRunning: Bool { isOver != nil }

    func begin(isOver: @escaping @MainActor () -> Void) { self.isOver = isOver }
    func end() { isOver = nil }
    func run() { isOver?() }
}

/// Deletions that are still held when the person leaves the app.
@MainActor @Suite(.serialized)
struct SendAfterLeavingTests {
    private let app = TestApp()
    private let time = InventedBackgroundTime()
    private var actions: ActionsModel { app.model.screen.actions }
    private var services: TriageServices { app.model.services }
    /// A change is sent one second after its time has come.
    private let untilSent = ChangeDelivery.deletionHold + 1
    private var deletedOnServer: [[Int]] {
        app.server.receivedChanges.filter { $0.status == "DELETED" }.map(\.messageIDs)
    }

    /// Deletes a message and leaves the app at once.
    private func deleteAndLeave() async throws -> SendAfterLeaving {
        await app.start()
        let leaving = SendAfterLeaving(services: services, actions: actions, time: time)
        actions.delete([try #require(services.library.message(key(1001)))])
        leaving.personLeft()
        #expect(time.isRunning, "iOS is asked at once")
        try await until { app.clock.nextWakeUp == untilSent }
        return leaving
    }

    @Test func aHeldDeletionIsSentInTheTimeThatIOSGives() async throws {
        let leaving = try await deleteAndLeave()
        #expect(deletedOnServer.isEmpty)
        app.clock.advance(by: untilSent)
        try await until { !time.isRunning }
        #expect(deletedOnServer == [[1001]])
        leaving.personCameBack()
        services.sync.sync()
        await app.sync()
        #expect(deletedOnServer == [[1001]])
        app.remove()
    }

    @Test func withoutEnoughTimeItIsSentOnceAtTheNextStart() async throws {
        let leaving = try await deleteAndLeave()
        app.clock.advance(by: 20)
        time.run()
        #expect(!time.isRunning, "iOS ends an app that does not give the time back")
        #expect(deletedOnServer.isEmpty)
        #expect(try await services.store.waitingChanges().count == 1)
        _ = leaving

        let next = app.restarted(after: 3600)
        await next.services.start()
        await next.services.sync.waitUntilDone()
        try await until { next.services.library.isLoaded && next.services.library.waitingChanges == 0 }
        next.services.sync.sync()
        await next.services.sync.waitUntilDone()
        #expect(deletedOnServer == [[1001]])
        #expect(next.services.library.message(key(1001)) == nil)
        app.remove()
    }

    @Test func aPersonWhoComesBackCanStillUndo() async throws {
        let leaving = try await deleteAndLeave()
        app.clock.advance(by: 20)
        leaving.personCameBack()
        #expect(!time.isRunning)
        actions.undoDeletion()
        await actions.waitUntilDone()
        app.clock.advance(by: 3600)
        services.sync.sync()
        await app.sync()
        #expect(deletedOnServer.isEmpty && services.library.message(key(1001)) != nil)
        app.remove()
    }

    @Test func nothingIsAskedForLongerThanNeeded() async throws {
        await app.start()
        let leaving = SendAfterLeaving(services: services, actions: actions, time: time)
        leaving.personLeft()
        try await until { !time.isRunning }
        app.remove()
    }
}
