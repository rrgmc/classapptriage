import AppKit
import ClassAppTriage
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct NotificationTests {
    private let app: TestApp
    private var model: NotificationsModel { app.model.notifications }
    private var center: InventedNotificationCenter { model.center as! InventedNotificationCenter }
    private var services: TriageServices { app.model.services }

    init() { app = TestApp() }

    private func start(permission: NotificationPermission = .allowed) async throws {
        center.currentPermission = permission
        model.start(app.model)
        await app.start()
        try await settle()
    }

    private func sync() async throws {
        services.sync.sync()
        await services.sync.waitUntilDone()
        try await settle()
    }

    /// Waits for the model to follow the messages.
    private func settle() async throws {
        await services.library.reload()
        for _ in 0..<5 {
            try await Task.sleep(for: .milliseconds(20))
            await model.waitUntilDone()
        }
    }

    private var shown: [String] { center.shown.map(\.body) }
    private var newest: Int { app.server.content { $0.messages[0].id } }

    @Test func aNewImportantMessageIsNotifiedInEveryInbox() async throws {
        try await start()
        #expect(center.posted.isEmpty)
        app.server.update { content in
            content.addNewMessage(summary: "Um")
            content.addNewMessage(summary: "Rotina: nada")
        }
        try await sync()
        #expect(shown == ["Um"])
        #expect(center.shown.first?.title == "Secretaria Inventada")
        #expect(center.shown.first?.subtitle == "Bia Exemplo")
        app.server.update { $0.addNewMessage(summary: "Two", inboxID: InventedContent.inboxIDs[1]) }
        try await sync()
        #expect(shown == ["Um", "Two"])
        #expect(center.posted.count == 2)
        app.remove()
    }

    @Test func aNotificationGoesAwayWithItsMessage() async throws {
        try await start()
        for summary in ["Read here", "Deleted here", "Read elsewhere", "Deleted elsewhere", "Routine later", "Stays"] {
            app.server.update { $0.addNewMessage(summary: summary) }
        }
        let last = newest
        let inbox = InventedContent.inboxIDs[0]
        try await sync()
        #expect(center.shown.count == 6)

        app.model.window.selection = [key(last - 5)]
        await app.model.window.reader.waitUntilDone()
        try await settle()
        #expect(!shown.contains("Read here"))
        try await services.store.add(.deleted, to: [key(last - 4)], sendAfter: .distantFuture)
        try await settle()
        #expect(!shown.contains("Deleted here"))

        app.server.update { content in
            content.setUnread(false, id: last - 3, inboxID: inbox)
            content.delete(id: last - 2, inboxID: inbox)
        }
        try await sync()
        #expect(Set(shown) == ["Routine later", "Stays"])
        app.model.rules.editor.perform(.add(TriageRule(name: "a", summaryPrefixes: ["routine"]), to: .routine))
        try await settle()
        try await settle()
        #expect(shown == ["Stays"])
        app.remove()
    }

    @Test func theBadgeCountsUnreadImportantMessages() async throws {
        try await start()
        let unread = services.library.inboxes.reduce(0) { $0 + $1.unreadCount(in: .important) }
        #expect(unread > 1)
        #expect(center.badge == unread)
        try await services.store.add(.read, to: [key(1001)], sendAfter: .distantFuture)
        try await settle()
        #expect(center.badge == unread - 1)
        services.settings.showsBadge = false
        try await settle()
        #expect(center.badge == 0)
        app.remove()
    }

    @Test func loggingOutRemovesEverything() async throws {
        try await start()
        let before = center.badge
        app.server.update { $0.addNewMessage(summary: "Um") }
        try await sync()
        #expect(center.shown.count == 1)
        #expect(center.badge == before + 1)
        try await services.signOut()
        try await settle()
        #expect(center.shown.isEmpty)
        #expect(center.badge == 0)
        app.remove()
    }

    @Test func thePermissionIsAskedForAfterTheFirstMessages() async throws {
        let app = TestApp(signedIn: false)
        let center = app.model.notifications.center as! InventedNotificationCenter
        app.model.notifications.start(app.model)
        await app.start()
        await app.model.notifications.waitUntilDone()
        #expect(center.requests == 0)
        await app.model.services.account.signIn(login: "ana@example.com", password: "x")
        await app.model.services.sync.waitUntilDone()
        for _ in 0..<50 where app.model.notifications.permission != .allowed {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(center.requests == 1)
        #expect(app.model.notifications.permission == .allowed)
        app.remove()
    }

    @Test func nothingIsAskedOrShownWhileNotificationsAreOff() async throws {
        services.settings.notifiesImportant = false
        try await start(permission: .undetermined)
        app.server.update { $0.addNewMessage(summary: "Um") }
        try await sync()
        #expect(center.requests == 0)
        #expect(center.posted.isEmpty)
        // Switching them on asks, and does not bring the old message.
        model.setNotifies(true)
        try await sync()
        #expect(center.requests == 1)
        #expect(center.posted.isEmpty)
        app.remove()
    }

    @Test func withoutThePermissionNothingIsShown() async throws {
        try await start(permission: .denied)
        app.server.update { $0.addNewMessage(summary: "Um") }
        try await sync()
        #expect(model.permission == .denied)
        #expect(center.posted.isEmpty)
        #expect(center.requests == 0)
        app.remove()
    }

    @Test func aClickOpensTheMessage() async throws {
        try await start()
        var opened = 0
        model.openMainWindow = { opened += 1 }
        app.model.window.show(.routine)
        center.onOpen(key(1002))
        #expect(opened == 1)
        #expect(app.model.window.mailbox?.kind == .important)
        #expect(app.model.window.selection == [key(1002)])
        app.remove()
    }

    @Test func aClickDuringMomentsShowsTheRightMailbox() async throws {
        try await start()
        let window = app.model.window
        window.show(.moments)
        window.moments.selection = 3001
        let other = key(2001, inbox: InventedContent.inboxIDs[1])
        center.onOpen(other)
        #expect(window.mailbox == Mailbox(inboxID: other.inboxID, kind: .important))
        #expect(window.selection == [other])
        #expect(window.reader.key == other)
        #expect(window.moments.selection == nil)
        app.remove()
    }

    @Test func aClickThatStartsTheAppOpensTheMessageWhenItIsLoaded() async throws {
        center.currentPermission = .allowed
        model.start(app.model)
        center.onOpen(key(2001, inbox: InventedContent.inboxIDs[1]))
        #expect(app.model.window.selection.isEmpty)
        await app.start()
        try await settle()
        #expect(app.model.window.selection == [key(2001, inbox: InventedContent.inboxIDs[1])])
        app.remove()
    }

    @Test func theIDNamesTheMessage() {
        let key = MessageKey(inboxID: 101, messageID: 9_000_000_000)
        #expect(ImportantNotice.key(of: ImportantNotice.id(of: key)) == key)
        #expect(ImportantNotice.key(of: "message:1") == nil)
        #expect(ImportantNotice.key(of: "other:1:2") == nil)
    }

    /// The real app of the tests, whose window can be closed.
    @Test func theMainWindowOpensAgain() async throws {
        func mainWindow() -> NSWindow? {
            NSApp.windows.first { $0.isVisible && $0.identifier?.rawValue.contains(AppModel.mainWindowID) == true }
        }
        func waitFor(_ condition: () -> Bool) async throws {
            for _ in 0..<150 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        }
        try await waitFor { mainWindow() != nil }
        mainWindow()?.close()
        #expect(mainWindow() == nil)
        AppModel.shared.notifications.openMainWindow()
        try await waitFor { mainWindow() != nil }
        #expect(mainWindow() != nil)
    }

    @Test func theTestsNeverUseTheSystem() {
        #expect(AppModel.shared.notifications.center is InventedNotificationCenter)
    }
}
