import ClassAppTriage
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

@MainActor
@Suite struct NoticeTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()

    private func services() -> TriageServices {
        workspace.services(server, tokenStore: MemoryTokenStore(InventedServer.signedIn))
    }

    private func take(_ app: TriageServices) async throws -> [String] {
        await app.library.reload()
        return try await app.store.takeNewNotable(from: app.library.inboxes).map(\.message.summary)
    }

    private func syncAndTake(_ app: TriageServices) async throws -> [String] {
        await app.syncNow()
        return try await take(app)
    }

    @Test func eachNewImportantMessageIsNotifiedOnce() async throws {
        let app = services()
        await app.startAndSync()
        #expect(try await take(app) == [])
        server.update {
            $0.addNewMessage(summary: "Um")
            $0.addNewMessage(summary: "Rotina: nada")
            $0.addNewMessage(summary: "Two", inboxID: secondInbox)
        }
        #expect(Set(try await syncAndTake(app)) == ["Um", "Two"])
        #expect(try await syncAndTake(app) == [])
        // Also after a restart.
        let again = services()
        await again.startAndSync()
        #expect(try await take(again) == [])
    }

    @Test func aMessageThatArrivedWhileTheAppWasClosedIsNotified() async throws {
        let app = services()
        await app.startAndSync()
        _ = try await take(app)
        server.update { $0.addNewMessage(summary: "Meanwhile") }
        let again = services()
        await again.startAndSync()
        #expect(try await take(again) == ["Meanwhile"])
    }

    @Test func readAndSentMessagesAreNotNotified() async throws {
        let app = services()
        await app.startAndSync()
        _ = try await take(app)
        server.update {
            $0.addNewMessage(summary: "Read")
            $0.setUnread(false, id: $0.messages[0].id, inboxID: firstInbox)
            $0.addNewMessage(summary: "Sent")
            $0.messages[0].sender.id = firstInbox
        }
        #expect(try await syncAndTake(app) == [])
        // It was already here, so it is no news when it becomes unread.
        server.update { $0.setUnread(true, id: $0.messages[1].id, inboxID: firstInbox) }
        #expect(try await syncAndTake(app) == [])
    }

    @Test func otherRulesMakeNoOldMessageNew() async throws {
        let app = services()
        await app.startAndSync()
        _ = try await take(app)
        try app.rules.save(TriageConfig())
        #expect(try await take(app) == [])
        server.update { $0.addNewMessage(summary: "Rotina: agora importante") }
        #expect(try await syncAndTake(app) == ["Rotina: agora importante"])
    }

    @Test func olderMessagesAreNotNew() async throws {
        server.update { content in
            for message in content.messages { content.setUnread(true, id: message.id, inboxID: message.inboxID) }
        }
        let app = services()
        try app.rules.save(TriageConfig())
        app.settings.messagesToLoad = 50
        await app.startAndSync()
        _ = try await take(app)
        let count = app.library.inbox(firstInbox)?.important.count ?? 0
        await app.loadOlderMessages(inboxID: firstInbox)
        await app.sync.waitUntilDone()
        #expect(try await take(app) == [])
        #expect(app.library.inbox(firstInbox)?.important.count ?? 0 > count)
    }

    @Test func aMessageThatWasDeletedAndComesBackIsNotNew() async throws {
        let app = services()
        await app.startAndSync()
        _ = try await take(app)
        let changes = try await app.store.add(.deleted, to: [key(1001)], sendAfter: .distantFuture)
        #expect(try await take(app) == [])
        try await app.store.remove(changes.map(\.id))
        #expect(try await take(app) == [])
    }

    @Test func aMessageWithAnUnknownStateWaits() async throws {
        let app = services()
        await app.startAndSync()
        _ = try await take(app)
        server.update { $0.addNewMessage(summary: "Later") }
        await app.syncNow()
        await app.library.reload()
        var inboxes = app.library.inboxes
        let index = try #require(inboxes[0].important.firstIndex { $0.message.summary == "Later" })
        inboxes[0].important[index].isRead = nil
        #expect(try await app.store.takeNewNotable(from: inboxes).isEmpty)
        #expect(try await take(app) == ["Later"])
    }

    @Test func anotherLoginStartsAnew() async throws {
        let app = services()
        await app.startAndSync()
        let old = app.library.inboxes
        _ = try await take(app)
        try await app.signOut()
        // The messages were read before the logout.
        #expect(try await app.store.takeNewNotable(from: old).isEmpty)
        await app.account.signIn(login: "ana@example.com", password: "x")
        await app.sync.waitUntilDone()
        #expect(try await take(app) == [])
    }

    @Test func lookingAtNewMessagesDoesNotTakeThem() async throws {
        let app = services()
        await app.startAndSync()
        #expect(try await app.store.newNotable(from: app.library.inboxes).isEmpty)
        _ = try await take(app)
        server.update { $0.addNewMessage(summary: "Um") }
        await app.syncNow()
        // An app that was stopped after the first look finds the message again.
        for _ in 0..<2 {
            #expect(try await app.store.newNotable(from: app.library.inboxes).map(\.message.summary) == ["Um"])
        }
        #expect(try await take(app) == ["Um"])
        #expect(try await app.store.newNotable(from: app.library.inboxes).isEmpty)
    }
}
