import AppKit
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct SearchTests {
    private let app = TestApp()
    private var window: MainWindowModel { app.model.window }

    private func search(_ query: String) async {
        window.search.query = query
        await window.search.run(in: window.inbox)
        window.deselectHiddenMessages()
    }

    private var found: [Int] { window.messages.map(\.key.messageID) }

    @Test func searchesTheInboxOrOnlyTheMailbox() async {
        await app.start()
        // The bigger scope is first: message 1005 is Routine, and the others are Important.
        await search("CLARA turma")
        #expect(window.mailbox?.kind == .important)
        #expect(found.starts(with: [1002, 1005, 1012]))
        #expect(window.search.isFinished)
        window.search.scope = .mailbox
        #expect(found == [1002, 1012])
        await search("nada disso")
        #expect(found.isEmpty)
        #expect(window.search.isFinished)
        await search("")
        #expect(found.count > 5)
        app.remove()
    }

    @Test func nothingIsSaidToBeMissingBeforeTheSearchIsDone() async {
        await app.start()
        window.search.query = "reuniao"
        #expect(window.search.isActive)
        #expect(!window.search.isFinished)
        await window.search.run(in: window.inbox)
        #expect(window.search.isFinished)
        #expect(found == [1001])
        app.remove()
    }

    @Test func commandsActOnlyOnMessagesThatTheListShows() async {
        await app.start()
        window.selection = [key(1001), key(1006)]
        await search("reuniao")
        #expect(window.selection == [key(1001)])
        app.remove()
    }

    @Test func anotherMailboxAndANotificationEndTheSearch() async {
        await app.start()
        await search("reuniao")
        window.show(.routine)
        #expect(!window.search.isActive)
        window.show(.important)
        await search("reuniao")
        window.open(key(1006))
        #expect(!window.search.isActive)
        #expect(window.selectedMessages.map(\.key) == [key(1006)])
        app.remove()
    }

    /// What ⌘F does, in the real window of the tests.
    @Test func theCommandPutsTheCursorIntoTheSearchField() async throws {
        let model = AppModel.shared.window
        func waitFor(_ condition: () -> Bool) async throws {
            for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        }
        func isInSearchField() -> Bool {
            NSApp.windows.contains { window in
                (window.firstResponder as? NSText)?.delegate is NSSearchField
            }
        }
        try await waitFor { model.mailbox != nil }
        try await Task.sleep(for: .milliseconds(300))
        model.search.isPresented = true
        try await waitFor(isInSearchField)
        #expect(isInSearchField())
        model.search.end()
    }
}
