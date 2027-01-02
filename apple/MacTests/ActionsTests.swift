import AppKit
import Foundation
import InventedClassApp
import SwiftUI
import Testing
import TriageKit

@testable import ClassAppTriageMac

/// The commands for messages, with an undo manager as the window has it.
@MainActor
struct ActionsTests {
    private let app = TestApp()
    private let undo = UndoManager()
    private var window: MainWindowModel { app.model.window }
    private var library: MailLibrary { app.model.services.library }

    private func start(_ kind: MailboxKind = .important) async {
        await app.start()
        // Otherwise it closes its groups after an event, and a test has none.
        undo.groupsByEvent = false
        window.actions.undoManager = undo
        window.show(kind)
    }

    /// Waits until the list shows what the commands did.
    private func settle() async {
        await window.actions.waitUntilDone()
        await library.reload()
        window.followLibrary()
    }

    /// The name of the next step in the Edit menu, or nil when the item is dimmed.
    private var undoTitle: String? { undo.canUndo ? undo.undoActionName : nil }
    private var redoTitle: String? { undo.canRedo ? undo.redoActionName : nil }

    private func title(_ resource: LocalizedStringResource) -> String { String(localized: resource) }

    /// Lets the hold of the deletions end, and sends them.
    private func sendDeletions() async {
        app.clock.advance(by: ChangeDelivery.deletionHold)
        app.model.services.sync.sync()
        await app.model.services.sync.waitUntilDone()
        await library.reload()
    }

    /// The Edit menu shows the steps of this one.
    @Test func theWindowHandsOverItsUndoManager() async throws {
        for _ in 0..<100 where AppModel.shared.window.actions.undoManager == nil {
            try await Task.sleep(for: .milliseconds(50))
        }
        let main = try #require(NSApp.windows.first { $0.identifier?.rawValue.contains(AppModel.mainWindowID) == true })
        #expect(main.undoManager === AppModel.shared.window.actions.undoManager)
    }

    // MARK: - Commands on the selection

    @Test func theWholeSelectionIsMarkedAndUndone() async {
        await start()
        window.selection = [key(1001), key(1002), key(1006)]
        window.actions.markRead(window.selectedMessages)
        await settle()
        #expect(window.selectedMessages.allSatisfy { $0.isRead == true })
        #expect(window.selection.count == 3)
        // Message 1006 was read before, so Undo leaves it alone.
        #expect(undoTitle == title(.Actions.undoMarkRead(count: 2)))

        undo.undo()
        await settle()
        #expect(library.message(key(1001))?.isRead == false)
        #expect(library.message(key(1002))?.isRead == false)
        #expect(library.message(key(1006))?.isRead == true)
        #expect(undoTitle == nil)
        #expect(redoTitle == title(.Actions.undoMarkRead(count: 2)))

        undo.redo()
        await settle()
        #expect(library.message(key(1001))?.isRead == true)
        #expect(undoTitle != nil && redoTitle == nil)
        app.remove()
    }

    @Test func undoOfReadAlsoWorksAfterItWasSent() async {
        await start()
        window.actions.markRead(window.messages.filter { $0.key == key(1001) })
        await settle()
        await sendDeletions()
        #expect(app.server.content { $0.message(1001, inboxID: 101)?.isUnread } == false)
        undo.undo()
        await settle()
        await sendDeletions()
        #expect(app.server.content { $0.message(1001, inboxID: 101)?.isUnread } == true)
        #expect(library.message(key(1001))?.isRead == false)
        app.remove()
    }

    @Test func aMessageThatThisInboxSentCannotBeUnread() async throws {
        await start()
        let messages = library.inboxes.flatMap { $0.important + $0.routine }
        let sent = try #require(messages.first { $0.isSent })
        #expect(!sent.canBeMarkedUnread)
        #expect(!sent.canBeMarkedRead)
        app.remove()
    }

    @Test func openingAMessageIsNoStep() async {
        await start()
        window.selection = [key(1001)]
        await window.reader.waitUntilDone()
        await settle()
        #expect(library.message(key(1001))?.isRead == true)
        #expect(undoTitle == nil)
        app.remove()
    }

    // MARK: - Deleting

    @Test func aDeletionSelectsTheNextMessage() async {
        await start()
        let list = window.messages.map(\.key)
        window.selection = [list[1], list[2]]
        window.actions.delete(window.selectedMessages)
        #expect(window.selection == [list[3]])
        // The next command comes before the list is up to date.
        window.actions.delete(window.selectedMessages)
        #expect(window.selection == [list[4]])
        await settle()
        #expect(window.messages.map(\.key) == [list[0]] + list[4...])
        #expect(window.selection == [list[4]])
        app.remove()
    }

    @Test func afterTheLastMessageTheOneAboveIsSelected() async throws {
        await start()
        let list = window.messages.map(\.key)
        let last = try #require(list.last)
        window.selection = [last]
        window.actions.delete(window.selectedMessages)
        #expect(window.selection == [list[list.count - 2]])
        await settle()
        window.selection = Set(window.messages.map(\.key))
        window.actions.delete(window.selectedMessages)
        await settle()
        #expect(window.messages.isEmpty)
        #expect(window.selection.isEmpty)
        app.remove()
    }

    @Test func deletingAnotherMessageKeepsTheSelection() async {
        await start()
        window.selection = [key(1006)]
        window.actions.delete(window.messages.filter { $0.key == key(1001) })
        await settle()
        #expect(window.selection == [key(1006)])
        #expect(library.message(key(1001)) == nil)
        app.remove()
    }

    @Test func severalStepsAreUndoneInTheirOrder() async {
        await start()
        window.selection = [key(1006), key(1007)]
        window.actions.delete(window.selectedMessages)
        await settle()
        window.actions.markRead(window.messages.filter { $0.key == key(1001) })
        await settle()
        window.actions.delete(window.messages.filter { $0.key == key(1002) })
        await settle()

        #expect(undoTitle == title(.Actions.undoDelete(count: 1)))
        undo.undo()
        await settle()
        #expect(library.message(key(1002)) != nil)
        #expect(undoTitle == title(.Actions.undoMarkRead(count: 1)))
        undo.undo()
        await settle()
        #expect(library.message(key(1001))?.isRead == false)
        #expect(undoTitle == title(.Actions.undoDelete(count: 2)))
        undo.undo()
        await settle()
        #expect(library.message(key(1006)) != nil && library.message(key(1007)) != nil)
        // The messages are selected as before.
        #expect(window.selection == [key(1006), key(1007)])
        #expect(undoTitle == nil)

        undo.redo()
        await settle()
        #expect(library.message(key(1006)) == nil)
        #expect(redoTitle == title(.Actions.undoMarkRead(count: 1)))

        await sendDeletions()
        #expect(app.server.receivedChanges.filter { $0.status == "DELETED" }.map(\.messageIDs) == [[1006, 1007]])
        app.remove()
    }

    @Test func theStepEndsWhenTheDeletionWasSent() async {
        await start()
        window.actions.markRead(window.messages.filter { $0.key == key(1001) })
        await settle()
        window.actions.markRead(window.messages.filter { $0.key == key(1002) })
        await settle()
        window.actions.delete(window.messages.filter { $0.key == key(1002) })
        await settle()
        await sendDeletions()
        // The step before it is about a message that is gone too. The first one is still offered.
        #expect(undoTitle == title(.Actions.undoMarkRead(count: 1)))
        undo.undo()
        await settle()
        #expect(library.message(key(1001))?.isRead == false)
        #expect(library.message(key(1002)) == nil)
        #expect(undoTitle == nil)
        #expect(!window.actions.cameTooLate)
        app.remove()
    }

    @Test func undoWithoutAConnectionWorksAfterTheHold() async {
        await start()
        app.server.behavior.isOffline = true
        window.actions.delete(window.messages.filter { $0.key == key(1001) })
        await settle()
        await sendDeletions()
        #expect(undoTitle == title(.Actions.undoDelete(count: 1)))
        undo.undo()
        await settle()
        #expect(library.message(key(1001)) != nil)
        app.remove()
    }

    @Test func undoThatComesTooLateSaysSo() async {
        await start()
        // Long enough for a slow machine, which must get to the undo before the answer.
        app.server.behavior.delay = .seconds(3)
        window.actions.delete(window.messages.filter { $0.key == key(1001) })
        await settle()
        app.clock.advance(by: ChangeDelivery.deletionHold)
        app.model.services.sync.sync()
        // The request is under way.
        while app.server.waitingRequests == 0 { await Task.yield() }
        #expect(undoTitle != nil)
        undo.undo()
        await settle()
        #expect(window.actions.cameTooLate)
        #expect(library.message(key(1001)) == nil)
        #expect(undoTitle == nil && redoTitle == nil)
        app.remove()
    }

    @Test func aRejectedDeletionIsNoLongerOffered() async {
        await start()
        app.server.behavior.rejectsChanges = true
        window.actions.delete(window.messages.filter { $0.key == key(1001) })
        await settle()
        await sendDeletions()
        #expect(library.message(key(1001)) != nil)
        #expect(app.model.services.changes.rejection?.count == 1)
        #expect(undoTitle == nil)
        app.remove()
    }

    // MARK: - The whole mailbox

    @Test func everythingIsMarkedAsReadInTheRoutineMailbox() async {
        await start(.routine)
        #expect(window.hasMailboxActions)
        window.actions.markRead(window.wholeMailbox)
        await settle()
        #expect(window.inbox?.unreadCount(in: .routine) == 0)
        #expect(window.inbox?.unreadCount(in: .important) == 3)
        undo.undo()
        await settle()
        #expect(window.inbox?.unreadCount(in: .routine) == 2)
        app.remove()
    }

    @Test func deletingEverythingAsksFirst() async throws {
        await start(.routine)
        let count = window.messages.count
        window.selection = [window.messages[0].key]
        window.actions.askToDeleteAll()
        let question = try #require(window.actions.question)
        #expect(question.keys.count == count)
        #expect(!question.includesHidden)
        #expect(window.messages.count == count)
        window.actions.deleteAll(question)
        await settle()
        #expect(window.messages.isEmpty)
        #expect(window.inbox?.important.isEmpty == false)
        #expect(undoTitle == title(.Actions.undoDelete(count: count)))
        undo.undo()
        await settle()
        #expect(window.messages.count == count)
        app.remove()
    }

    @Test func theQuestionNamesWhatIsNotObvious() {
        func explanation(hasMore: Bool, includesHidden: Bool) -> String {
            ActionsModel.DeleteAllQuestion(keys: [key(1)], hasMore: hasMore, includesHidden: includesHidden).explanation
        }
        let undo = title(.Actions.deleteAllUndo(seconds: 30))
        #expect(explanation(hasMore: false, includesHidden: false) == undo)
        #expect(explanation(hasMore: true, includesHidden: false) == title(.Actions.deleteAllOlder) + " " + undo)
        #expect(explanation(hasMore: false, includesHidden: true) == title(.Actions.deleteAllHidden) + " " + undo)
    }

    @Test func loggingOutForgetsTheSteps() async throws {
        await start()
        window.actions.delete(window.messages.filter { $0.key == key(1001) })
        await settle()
        try await app.model.services.signOut()
        #expect(undoTitle == nil)
        app.remove()
    }

    // MARK: - The state

    @Test func theStateFollowsTheConnectionAndTheSession() async {
        await start()
        let services = app.model.services
        #expect(SyncState(services) == .upToDate)
        app.server.behavior.isOffline = true
        while services.sync.isOnline { await Task.yield() }
        #expect(SyncState(services) == .noConnection)
        app.server.behavior.isOffline = false
        while !services.sync.isOnline { await Task.yield() }
        await services.sync.waitUntilDone()
        #expect(SyncState(services) == .upToDate)
        app.server.behavior.isSessionExpired = true
        services.sync.sync()
        await services.sync.waitUntilDone()
        #expect(SyncState(services) == .sessionExpired)
        app.remove()
    }
}
