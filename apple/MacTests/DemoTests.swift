import ClassApp
import ClassAppTriage
import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageMac

/// The demo, started from an app where nobody is signed in.
@MainActor @Suite(.serialized)
struct DemoTests {
    private let app = TestApp(signedIn: false)
    private let host: AppHost
    private var real: TriageServices { app.model.services }

    init() async {
        host = AppHost(real: app.model)
        host.start()
        for _ in 0..<200 where app.model.services.account.state == .starting { try? await Task.sleep(for: .milliseconds(10)) }
    }

    private func startDemo() async throws -> DemoSession {
        host.startDemo()
        let demo = try #require(host.demo)
        for _ in 0..<500 where demo.model.services.library.inboxes.allSatisfy({ $0.important.isEmpty }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        await demo.model.services.sync.waitUntilDone()
        await demo.model.services.library.reload()
        demo.model.window.followLibrary()
        return demo
    }

    @Test func itShowsTheSchoolInTheLanguageOfTheApp() async throws {
        let demo = try await startDemo()
        #expect(host.app === demo.model)
        #expect(demo.model.window.mailbox?.inboxID == demo.inboxID)
        #expect(demo.model.rules.editor.rules(in: .routine).map(\.rule) == InventedServer.demoRules.routine)
        for inbox in demo.model.services.library.inboxes {
            #expect(inbox.important.contains { $0.message.surveysCount > 0 })
            #expect(!inbox.routine.isEmpty)
        }
        #expect(InventedServer.inboxID(language: "en") != InventedServer.inboxID(language: "pt"))
        await host.exitDemo()
        app.remove()
    }

    @Test func itLeavesTheRealAppAlone() async throws {
        real.settings.messagesToLoad = 500
        let rules = real.rules.config
        let demo = try await startDemo()
        #expect(demo.model.services.settings.messagesToLoad == 200)
        demo.model.services.settings.messagesToLoad = 50
        try demo.model.services.rules.save(.default)
        #expect(app.server.operations.isEmpty)

        await host.exitDemo()
        #expect(host.app === app.model)
        #expect(real.account.state == .signedOut)
        #expect(real.settings.messagesToLoad == 500)
        #expect(real.settings.lastLogin.isEmpty)
        #expect(real.rules.config == rules)
        #expect(app.server.operations.isEmpty)
        app.remove()
    }

    @Test func itNeverLooksForUpdatesOrOpensClassApp() async throws {
        let demo = try await startDemo()
        #expect(!demo.model.services.updates.canCheck)
        #expect(demo.model.window.isDemo)
        await #expect(throws: URLError.self) {
            _ = try await InventedServer.session.data(from: URL(string: "https://web.classapp.com.br/graphql")!)
        }
        await host.exitDemo()
        app.remove()
    }

    @Test func itComesBackAfterARestartWithFreshMessages() async throws {
        let demo = try await startDemo()
        demo.server.update { $0.delete(id: 1001, inboxID: InventedContent.inboxIDs[0]) }

        let restarted = AppHost(real: AppModel(environment: app.environment))
        restarted.start()
        let second = try #require(restarted.demo)
        #expect(second.server.content { $0.message(1001, inboxID: InventedContent.inboxIDs[0])?.isDeleted } == false)
        await restarted.exitDemo()
        #expect(!real.settings.isInDemo)
        await host.exitDemo()
        app.remove()
    }

    @Test func aNewMessageArrives() async throws {
        let demo = DemoSession()
        demo.start(newsDelay: .milliseconds(300))
        let services = demo.model.services
        for _ in 0..<500 where services.library.inbox(demo.inboxID)?.important.first?.message.summary.hasPrefix("Import") != true {
            try await Task.sleep(for: .milliseconds(10))
        }
        let first = services.library.inbox(demo.inboxID)?.important.first
        #expect(first?.message.summary.hasPrefix("Import") == true)
        #expect(first?.isRead == false)
        await demo.stop()
        app.remove()
    }

    @Test func aPersonWhoIsSignedInNeverSeesIt() async {
        let signedIn = TestApp()
        let host = AppHost(real: signedIn.model)
        await signedIn.start()
        host.start()
        host.startDemo()
        #expect(host.demo == nil)
        #expect(!signedIn.model.services.settings.isInDemo)
        signedIn.remove()
        app.remove()
    }

    @Test func theLoginOfTheDemo() {
        #expect(DemoLogin.matches(login: " Demo ", password: "demo"))
        #expect(!DemoLogin.matches(login: "demo@example.com", password: "demo"))
        #expect(!DemoLogin.matches(login: "demo", password: "other"))
        app.remove()
    }
}
