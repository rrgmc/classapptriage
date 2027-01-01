import ClassApp
import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageiOS

@MainActor
struct SignInTests {
    @Test func aPasswordIsEnough() async {
        let app = TestApp(signedIn: false)
        await app.start()
        let account = app.model.services.account
        #expect(account.state == .signedOut)
        await account.signIn(login: "person@example.com", password: "wrong")
        #expect(account.problem?.text.isEmpty == false)
        await account.signIn(login: "person@example.com", password: "right")
        await app.sync()
        #expect(account.state == .signedIn)
        #expect(app.model.screen.inbox?.important.isEmpty == false)
        app.remove()
    }

    @Test func aCodeIsAskedForAndExplained() async {
        let app = TestApp(signedIn: false)
        await app.start()
        let account = app.model.services.account
        await account.signIn(login: "code@example.com", password: "x")
        #expect(account.state == .needsCode(Contact(parsing: "code@example.com"), keepsMessages: false))
        #expect(String(localized: account.signInExplanation(isRenewing: false)).contains("code@example.com"))
        await account.submit(code: "wrong")
        #expect(account.problem != nil)
        await account.submit(code: "12 34")
        #expect(account.state == .signedIn)
        app.remove()
    }

    @Test func anExpiredSessionKeepsTheMessages() async {
        let app = TestApp()
        await app.start()
        let account = app.model.services.account
        app.server.behavior.isSessionExpired = true
        app.model.services.sync.sync()
        await app.sync()
        #expect(account.state == .expired)
        #expect(SyncState(app.model.services) == .sessionExpired)
        #expect(app.model.screen.inbox?.important.isEmpty == false)

        await account.signIn(login: InventedServer.signedIn.login, password: "right")
        await app.sync()
        #expect(SyncState(app.model.services) == .upToDate)
        app.remove()
    }

    @Test func logoutForgetsTheMailbox() async throws {
        let app = TestApp()
        await app.start()
        app.model.screen.tab = .routine
        #expect(app.model.services.settings.selectedMailbox?.kind == .routine)
        try await app.model.services.signOut()
        #expect(app.model.services.account.state == .signedOut)
        #expect(app.model.services.settings.selectedMailbox == nil)
        #expect(app.model.services.library.inboxes.isEmpty)
        app.remove()
    }

    @Test func aNewCopyOfTheAppForgetsTheOldSession() throws {
        let folder = URL.temporaryDirectory.appending(path: "first-start-\(UUID().uuidString)")
        let keychain = MemoryTokenStore(InventedServer.signedIn)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        FirstStart.forgetOldSession(in: keychain, folder: folder)
        #expect(keychain.load() != nil)
        try FileManager.default.removeItem(at: folder)
        FirstStart.forgetOldSession(in: keychain, folder: folder)
        #expect(keychain.load() == nil)
    }
}
