import ClassApp
import ClassAppTriage
import Foundation
import InventedClassApp
import Testing
import TriageKit
import os

@testable import ClassAppTriageiOS

/// A Keychain that counts how often it is used.
private final class CountingTokenStore: TokenStore {
    private let count = OSAllocatedUnfairLock(initialState: 0)
    var uses: Int { count.withLock { $0 } }

    func load() -> StoredSession? { count.withLock { $0 += 1; return nil } }
    func save(_ session: StoredSession) { count.withLock { $0 += 1 } }
    func clear() { count.withLock { $0 += 1 } }
}

/// The demo, started from an app where nobody is signed in and that has no connection.
@MainActor @Suite(.serialized)
struct DemoTests {
    private let keychain = CountingTokenStore()
    private let app: TestApp
    private let host: AppHost
    private var real: TriageServices { app.model.services }

    init() async throws {
        var behavior = InventedServer.Behavior.quick
        behavior.isOffline = true
        app = TestApp(behavior, tokenStore: keychain)
        host = AppHost(real: app.model)
        host.start()
        let account = app.model.services.account
        try await until { account.state == .signedOut }
    }

    private func startDemo() async throws -> DemoSession {
        // What the link on the sign-in does.
        let start = try #require(app.model.startDemo)
        start()
        let demo = try #require(host.demo)
        demo.server.behavior = .quick
        try await until { demo.model.services.library.inboxes.contains { !$0.important.isEmpty } }
        await demo.model.services.sync.waitUntilDone()
        await demo.model.services.library.reload()
        demo.model.screen.followLibrary()
        return demo
    }

    @Test func itOpensWithoutAConnection() async throws {
        let demo = try await startDemo()
        #expect(host.app === demo.model)
        #expect(demo.model.services.account.state == .signedIn)
        #expect(demo.model.screen.tab == .important)
        #expect(demo.model.screen.inboxID == demo.inboxID)
        let inbox = try #require(demo.model.screen.inbox)
        #expect(!inbox.important.isEmpty && !inbox.routine.isEmpty)
        // The messages came from the server in memory.
        #expect(!demo.server.operations.isEmpty)
        await host.exitDemo()
        app.remove()
    }

    @Test func itNeverConnects() async throws {
        let demo = try await startDemo()
        #expect(demo.model.screen.isDemo)
        #expect(!demo.model.services.updates.canCheck)
        // Its session has no way to a real server.
        for address in ["https://web.classapp.com.br/graphql", "https://example.com/"] {
            await #expect(throws: URLError.self) {
                _ = try await InventedServer.session.data(from: URL(string: address)!)
            }
        }
        await host.exitDemo()
        app.remove()
    }

    @Test func itLeavesTheRealAppAlone() async throws {
        real.settings.messagesToLoad = 500
        let rules = real.rules.config
        let used = keychain.uses
        let demo = try await startDemo()
        #expect(demo.model.services.settings.messagesToLoad == 200)
        demo.model.services.settings.messagesToLoad = 50
        demo.model.screen.tab = .routine
        try demo.model.services.rules.save(.default)

        await host.exitDemo()
        #expect(host.app === app.model)
        #expect(real.account.state == .signedOut)
        #expect(real.settings.messagesToLoad == 500)
        #expect(real.settings.lastLogin.isEmpty)
        #expect(real.settings.selectedMailbox == nil)
        #expect(real.rules.config == rules)
        #expect(app.server.operations.isEmpty)
        #expect(keychain.uses == used)
        app.remove()
    }

    @Test func itComesBackAfterARestartAndThenEnds() async throws {
        _ = try await startDemo()
        let restarted = AppHost(real: AppModel(environment: app.environment))
        let used = keychain.uses
        restarted.start()
        #expect(restarted.demo != nil)
        // The real app, and with it the Keychain, waits for the end of the demo.
        #expect(keychain.uses == used)
        await restarted.exitDemo()
        #expect(!real.settings.isInDemo)
        await host.exitDemo()
        app.remove()
    }

    @Test func aPersonWhoIsSignedInNeverSeesIt() async {
        let signedIn = TestApp()
        let host = AppHost(real: signedIn.model)
        await signedIn.start()
        host.start()
        host.startDemo()
        #expect(host.demo == nil)
        signedIn.remove()
        app.remove()
    }
}
