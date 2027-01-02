import Foundation
import InventedClassApp
import Security
import Testing
import TriageKit

@testable import ClassAppTriageiOS

@MainActor @Suite(.serialized)
struct NotificationTests {
    private let app = TestApp()
    private var model: AppModel { app.model }
    private var screen: MainScreenModel { model.screen }
    private var services: TriageServices { model.services }
    private var center: InventedNotificationCenter { model.notifications.center as! InventedNotificationCenter }

    /// Opens the app, and waits for the first messages.
    private func open(permission: NotificationPermission = .allowed) async throws {
        center.currentPermission = permission
        model.start()
        model.personCame()
        try await until { services.sync.lastSuccess != nil }
        try await settle()
    }

    private func settle() async throws {
        await app.sync()
        for _ in 0..<5 {
            try await Task.sleep(for: .milliseconds(20))
            await model.notifications.waitUntilDone()
        }
    }

    private func sync() async throws {
        services.sync.sync()
        try await settle()
    }

    @Test func theAppInFrontAlsoNotifiesOnce() async throws {
        try await open()
        app.server.update { $0.addNewMessage(summary: "Um") }
        try await sync()
        try await sync()
        #expect(center.posted.map(\.body) == ["Um"])
        #expect(center.posted.first?.title == "Secretaria Inventada")
        #expect(center.posted.first?.subtitle == "Bia Exemplo")

        // It leaves when the message was read.
        screen.open(key(app.server.content { $0.messages[0].id }))
        await screen.reading?.reader.waitUntilDone()
        try await settle()
        #expect(center.shown.isEmpty)
        app.remove()
    }

    @Test func theBadgeFollowsTheUnreadImportantMessages() async throws {
        try await open()
        let unread = services.library.inboxes.reduce(0) { $0 + $1.unreadCount(in: .important) }
        #expect(unread > 1 && center.badge == unread)
        screen.open(key(1002))
        await screen.reading?.reader.waitUntilDone()
        try await settle()
        #expect(center.badge == unread - 1)
        services.settings.showsBadge = false
        try await settle()
        #expect(center.badge == 0)
        app.remove()
    }

    @Test func iOSIsNotAskedBeforeThePersonWantsIt() async throws {
        try await open(permission: .undetermined)
        #expect(center.requests == 0)
        #expect(model.notifications.isPermissionKnown)
        await model.notifications.askForPermission()
        #expect(center.requests == 1 && model.notifications.permission == .allowed)
        app.server.update { $0.addNewMessage(summary: "Um") }
        try await sync()
        #expect(center.posted.count == 1)
        app.remove()
    }

    @Test func aTapOpensTheMessageInItsInboxAndTab() async throws {
        try await open()
        screen.tab = .search
        screen.isInSettings = true
        screen.readings[.important]?.selected = []
        let other = key(2001, inbox: InventedContent.inboxIDs[1])
        center.onOpen(other)
        #expect(screen.inboxID == other.inboxID && screen.tab == .important)
        #expect(screen.reading?.key == other)
        #expect(!screen.isInSettings && screen.reading?.isSelecting == false)
        app.remove()
    }

    @Test func aTapThatStartsTheAppOpensTheMessage() async throws {
        // The app was used before, with another inbox and tab.
        try await open()
        screen.tab = .routine
        model.personLeft()
        let other = key(2001, inbox: InventedContent.inboxIDs[1])

        let next = app.restarted(after: 3600)
        let center = next.notifications.center as! InventedNotificationCenter
        center.currentPermission = .allowed
        next.start()
        center.onOpen(other)
        next.personCame()
        try await until { next.screen.reading?.reader.phase == .shown }
        next.screen.followLibrary()
        #expect(next.screen.inboxID == other.inboxID && next.screen.tab == .important)
        #expect(next.screen.reading?.key == other)
        app.remove()
    }

    @Test func aTapOnAMessageThatIsGoneSaysSo() async throws {
        try await open()
        screen.tab = .moments
        screen.isInSettings = true
        center.onOpen(key(9_999))
        try await sync()
        #expect(screen.isMessageGone && screen.tab == .important && !screen.isInSettings)
        #expect(screen.reading?.key == nil)
        // Only once.
        screen.isMessageGone = false
        try await sync()
        #expect(!screen.isMessageGone)
        app.remove()
    }

    @Test func theDemoCleansUp() async throws {
        let demo = DemoSession()
        let center = demo.model.notifications.center as! InventedNotificationCenter
        center.currentPermission = .allowed
        demo.server.behavior = .quick
        // After the first sync, also on an old iPad.
        demo.start(newsDelay: .seconds(3))
        try await until { center.posted.count == 1 }
        try await until { center.badge > 0 }
        await demo.stop()
        try await until { center.badge == 0 && center.shown.isEmpty }
        #expect(center.requests == 0)
        app.remove()
    }

    @Test func theTestsNeverUseTheSystem() {
        #expect(AppModel.shared.notifications.center is InventedNotificationCenter)
        #expect(AppModel.shared.backgroundChecks?.scheduler is InventedCheckScheduler)
        app.remove()
    }

    // MARK: - While the iPhone is locked

    /// A background check reads the session while the iPhone is locked.
    @Test func theSessionIsReadableAfterTheFirstUnlock() throws {
        let service = "ClassAppTriage-tests-\(UUID().uuidString)"
        let store = KeychainTokenStore(service: service)
        try store.save(InventedServer.signedIn)
        defer { try? store.clear() }
        var result: CFTypeRef?
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
        ]
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        #expect(
            attributes[kSecAttrAccessible as String] as? String
                == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    /// iOS protects new files until the first unlock, unless somebody asks for more. Only a real iPhone reports it.
    @Test func noFileIsProtectedLonger() async throws {
        try await open()
        let folder = app.environment.folder
        let files = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        var count = 0
        for case let file as URL in files.allObjects {
            count += 1
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
            if let protection = attributes[.protectionKey] as? FileProtectionType {
                #expect(protection == .completeUntilFirstUserAuthentication)
            }
        }
        #expect(count > 0)
        app.remove()
    }
}
