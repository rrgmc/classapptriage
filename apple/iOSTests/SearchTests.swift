import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageiOS

/// The search in the stored messages of an inbox.
@MainActor @Suite(.serialized)
struct SearchTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }

    private func search(_ query: String) async {
        screen.tab = .search
        screen.search.query = query
        await screen.search.run(in: screen.inbox)
    }

    private var found: [Int] { screen.messages.map(\.key.messageID) }

    @Test func itFindsImportantAndRoutineMessages() async {
        await app.start()
        await search("")
        #expect(screen.messages.isEmpty, "Before something is typed, there is nothing to show")
        await search("CLARA turma")
        #expect(found.starts(with: [1002, 1005, 1012]))
        await search("nada disso")
        #expect(found.isEmpty && screen.search.isFinished)
        app.remove()
    }

    @Test func itWorksWithoutAConnection() async throws {
        await app.start()
        app.server.behavior.isOffline = true
        try await until { !app.model.services.sync.isOnline }
        await search("reuniao")
        #expect(found == [1001])
        app.remove()
    }

    @Test func commandsActOnWhatWasFound() async throws {
        await app.start()
        await search("clara")
        let all = screen.messages.map(\.key)
        screen.reading?.selected = [all[0], all[1]]
        screen.actions.delete(screen.selectedMessages)
        await screen.actions.waitUntilDone()
        await app.sync()
        await screen.search.run(in: screen.inbox)
        #expect(screen.messages.map(\.key) == Array(all.dropFirst(2)))
        // There are no commands for a whole mailbox here.
        #expect(screen.wholeMailbox.isEmpty)
        screen.actions.askToDeleteAll()
        #expect(screen.actions.question == nil)

        // A message that the search no longer shows is not selected either.
        screen.reading?.selected = [all[2]]
        await search("nada disso")
        #expect(screen.selectedMessages.isEmpty)
        app.remove()
    }

    @Test func aFoundMessageOpensInTheSearch() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        await search("reuniao")
        // Before the message is there, the only row says that nothing was found.
        try await until {
            if screen.readings[.search]?.key == nil, window.rowCount == 1 { try? window.tapRow(0) }
            return screen.readings[.search]?.key == key(1001)
        }
        try await until { window.message != nil }
        #expect(screen.readings[.important]?.key == nil)
        // The search field does not come back empty.
        try window.goBack()
        try await until { screen.readings[.search]?.key == nil && window.list != nil }
        #expect(found == [1001])
        window.close()
        app.remove()
    }

    @Test func anotherInboxIsSearchedForTheSameWords() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        await search("a")
        try await until { !screen.messages.isEmpty }
        screen.inboxID = InventedContent.inboxIDs[1]
        try await until {
            !screen.messages.isEmpty && screen.messages.allSatisfy { $0.key.inboxID == InventedContent.inboxIDs[1] }
        }
        window.close()
        app.remove()
    }

    @Test func aLogoutForgetsTheSearch() async throws {
        await app.start()
        await search("reuniao")
        screen.reset()
        #expect(!screen.search.isActive && screen.messages.isEmpty)
        app.remove()
    }
}
