import AppKit
import ClassAppTriage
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

    /// "Delete All" means the mailbox, and "Delete" only what the search shows.
    @Test(arguments: SearchScope.allCases)
    func deleteAllAlsoTakesTheMessagesThatTheSearchHides(scope: SearchScope) async throws {
        await app.start()
        window.show(.routine)
        window.search.scope = scope
        let all = Set(window.wholeMailbox.map(\.key))
        let important = window.inbox?.important.map(\.key)
        await search("cardapio")
        #expect(!window.messages.isEmpty)
        #expect(window.messages.count < all.count)
        #expect(Set(window.wholeMailbox.map(\.key)) == all)

        window.actions.askToDeleteAll()
        let question = try #require(window.actions.question)
        #expect(Set(question.keys) == all)
        #expect(question.includesHidden)
        window.actions.deleteAll(question)
        await window.actions.waitUntilDone()
        await app.model.services.library.reload()
        #expect(window.wholeMailbox.isEmpty)
        #expect(window.inbox?.important.map(\.key) == important)
        app.remove()
    }

    @Test func aDeletionInASearchSelectsTheNextMessageFound() async {
        await app.start()
        await search("clara")
        let list = window.messages
        window.selection = [list[1].key]
        window.actions.delete(window.selectedMessages)
        await window.actions.waitUntilDone()
        await app.model.services.library.reload()
        await window.search.run(in: window.inbox)
        window.deselectHiddenMessages()
        #expect(window.messages.map(\.key) == [list[0].key] + list.dropFirst(2).map(\.key))
        #expect(window.selection == [list[2].key])
        app.remove()
    }

    /// In the main window, a rule and a deletion are steps of the same undo manager.
    @Test func undoTakesBackARuleAndADeletionInTheirOrder() async throws {
        await app.start()
        let undo = UndoManager()
        undo.groupsByEvent = false
        window.actions.undoManager = undo
        let editor = app.model.rules.editor
        let before = editor.config
        window.actions.delete([try #require(app.model.services.library.message(key(1006)))])
        undo.beginUndoGrouping()
        window.makeRule(from: [key(1001)])
        app.model.rules.perform(try #require(window.ruleDraft).change, undoManager: undo)
        undo.endUndoGrouping()
        await window.actions.waitUntilDone()

        // A change in the settings ends the step of the rule here, and keeps the deletion.
        undo.undo()
        #expect(editor.config == before)
        undo.redo()
        #expect(editor.config != before)
        let settings = UndoManager()
        app.model.rules.perform(.replaceAll(TriageConfig()), undoManager: settings)
        #expect(undo.canUndo)
        undo.undo()
        await window.actions.waitUntilDone()
        await app.model.services.library.reload()
        #expect(app.model.services.library.message(key(1006)) != nil)
        #expect(!undo.canUndo)
        app.remove()
    }

    @Test func momentsHaveNoSearchAndNoRules() async {
        await app.start()
        await search("clara")
        window.selection = [window.messages[0].key]
        window.show(.moments)
        #expect(!window.search.isActive)
        #expect(window.selectedMessages.isEmpty)
        await search("clara")
        #expect(window.messages.isEmpty)
        window.makeRule(from: [key(1001)])
        #expect(window.ruleDraft == nil)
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
        try await waitFor { !model.messages.isEmpty }
        try await Task.sleep(for: .milliseconds(300))
        model.search.isPresented = true
        try await waitFor(isInSearchField)
        #expect(isInSearchField())

        // The Delete key belongs to the text here, although it is also the shortcut for deleting messages.
        try await waitFor { model.isEditingText }
        #expect(model.isEditingText)
        let count = model.wholeMailbox.count
        model.selection = [try #require(model.messages.first).key]
        try await Task.sleep(for: .milliseconds(200))
        let main = try #require(NSApp.windows.first { ($0.firstResponder as? NSText)?.delegate is NSSearchField })
        for (text, code) in [("x", UInt16(7)), ("\u{7F}", 51), ("\u{7F}", 51)] {
            NSApp.sendEvent(
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: main.windowNumber, context: nil, characters: text,
                        charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)))
            try await Task.sleep(for: .milliseconds(200))
        }
        await model.actions.waitUntilDone()
        await model.services.library.reload()
        #expect(model.wholeMailbox.count == count)
        #expect(model.search.query.isEmpty)

        // The list gets the key back with the focus.
        main.makeFirstResponder(nil)
        try await waitFor { !model.isEditingText }
        #expect(!model.isEditingText)
        model.selection = []
        model.search.end()
    }
}
