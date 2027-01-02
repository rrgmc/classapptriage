import Foundation
import InventedClassApp
import SwiftUI
import Testing
import TriageKit
import UIKit

@testable import ClassAppTriageiOS

/// The commands for messages, Undo, and the selection of several messages.
@MainActor @Suite(.serialized)
struct ActionsTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }
    private var actions: ActionsModel { screen.actions }
    private var services: TriageServices { app.model.services }
    private var library: MailLibrary { services.library }

    /// Waits until the lists show what the commands did.
    private func settle() async {
        await actions.waitUntilDone()
        await library.reload()
        screen.followLibrary()
    }

    private func delete(_ id: Int) async throws {
        actions.delete([try #require(library.message(key(id)))])
        await settle()
    }

    /// Lets the hold of the deletions end, and sends them.
    private func sendDeletions() async {
        app.clock.advance(by: ChangeDelivery.deletionHold)
        services.sync.sync()
        await app.sync()
    }

    private var deletedOnServer: [[Int]] {
        app.server.receivedChanges.filter { $0.status == "DELETED" }.map(\.messageIDs)
    }

    // MARK: - Undo

    @Test func aDeletionCanBeTakenBackUntilItIsSent() async throws {
        await app.start()
        try await delete(1001)
        #expect(library.message(key(1001)) == nil)
        #expect(actions.heldDeletion?.count == 1)
        app.clock.advance(by: ChangeDelivery.deletionHold - 1)
        services.sync.sync()
        await app.sync()
        #expect(actions.heldDeletion != nil)

        actions.undoDeletion()
        #expect(actions.heldDeletion == nil)
        await settle()
        #expect(library.message(key(1001)) != nil)
        await sendDeletions()
        #expect(deletedOnServer.isEmpty)

        try await delete(1001)
        await sendDeletions()
        #expect(deletedOnServer == [[1001]])
        #expect(actions.heldDeletion == nil && !actions.cameTooLate)
        app.remove()
    }

    @Test func eachDeletionIsOfferedTheLastOneFirst() async throws {
        await app.start()
        try await delete(1001)
        app.clock.advance(by: 10)
        actions.delete(screen.messages.filter { [1002, 1006].contains($0.key.messageID) })
        await settle()
        #expect(actions.heldDeletion?.count == 2)
        actions.undoDeletion()
        await settle()
        #expect(library.message(key(1002)) != nil && library.message(key(1006)) != nil)
        #expect(actions.heldDeletion?.count == 1)
        actions.undoDeletion()
        await settle()
        #expect(library.message(key(1001)) != nil)
        #expect(actions.heldDeletion == nil)
        app.remove()
    }

    @Test func hidingTheOfferDoesNotStopTheDeletion() async throws {
        await app.start()
        try await delete(1001)
        actions.forgetDeletions()
        #expect(actions.heldDeletion == nil)
        await sendDeletions()
        #expect(deletedOnServer == [[1001]])
        app.remove()
    }

    @Test func anUndoThatComesTooLateSaysSo() async throws {
        await app.start()
        // Long enough for a slow machine, which must get to the undo before the answer.
        app.server.behavior.delay = .seconds(3)
        try await delete(1001)
        app.clock.advance(by: ChangeDelivery.deletionHold)
        services.sync.sync()
        // The request is under way.
        try await until { app.server.waitingRequests > 0 }
        #expect(actions.heldDeletion != nil)
        actions.undoDeletion()
        await settle()
        #expect(actions.cameTooLate)
        #expect(library.message(key(1001)) == nil)
        app.remove()
    }

    @Test func undoWorksWithoutAConnection() async throws {
        await app.start()
        app.server.behavior.isOffline = true
        try await until { !services.sync.isOnline }
        try await delete(1001)
        await sendDeletions()
        #expect(library.waitingChanges == 1)
        #expect(SyncState(services) == .noConnection)
        #expect(actions.heldDeletion != nil)
        actions.undoDeletion()
        await settle()
        #expect(library.message(key(1001)) != nil)
        #expect(library.waitingChanges == 0)
        app.remove()
    }

    @Test func aRejectedDeletionBringsTheMessageBackAndSaysSo() async throws {
        await app.start()
        app.server.behavior.rejectsChanges = true
        try await delete(1001)
        await sendDeletions()
        #expect(library.message(key(1001)) != nil)
        #expect(services.changes.rejection?.count == 1)
        #expect(actions.heldDeletion == nil)
        app.remove()
    }

    @Test func aLogoutForgetsTheDeletions() async throws {
        await app.start()
        try await delete(1001)
        try await services.signOut()
        #expect(actions.heldDeletion == nil)
        app.remove()
    }

    // MARK: - The open message

    @Test func deletingTheOpenMessageGoesBackToTheList() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        screen.open(key(1002))
        try await until { window.message != nil && window.list == nil }
        actions.delete([try #require(library.message(key(1002)))])
        #expect(screen.reading?.key == nil)
        try await until { window.list != nil && window.message == nil }
        await settle()
        // Nothing opens in its place, also not after Undo, because that would mark a message as read.
        actions.undoDeletion()
        await settle()
        #expect(library.message(key(1002)) != nil && screen.reading?.key == nil)
        window.close()
        app.remove()
    }

    @Test func deletingAnotherMessageKeepsTheOpenOne() async throws {
        await app.start()
        screen.open(key(1002))
        try await delete(1001)
        #expect(screen.reading?.key == key(1002))
        app.remove()
    }

    @Test func anOpenMessageStaysUnreadAfterTheCommand() async throws {
        await app.start()
        screen.open(key(1001))
        let reader = try #require(screen.reading).reader
        await reader.waitUntilDone()
        await settle()
        actions.markUnread([try #require(reader.listed)])
        await settle()
        #expect(reader.listed?.isRead == false && reader.key == key(1001))
        await sendDeletions()
        #expect(app.server.content { $0.message(1001, inboxID: 101)?.isUnread } == true)
        app.remove()
    }

    // MARK: - Several messages

    @Test func aTapOpensAMessageAndDuringASelectionSelectsIt() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        let keys = screen.messages.map(\.key)
        try await until { window.rowCount >= keys.count }
        screen.reading?.selected = []
        try await until { window.isEditing }
        try window.tapRow(0)
        try await until { screen.reading?.selected == [keys[0]] }
        try window.tapRow(2)
        try await until { screen.reading?.selected == [keys[0], keys[2]] }
        #expect(screen.selectedMessages.map(\.key) == [keys[0], keys[2]])
        #expect(screen.reading?.key == nil)
        try await until { window.list != nil && window.message == nil }

        screen.reading?.selected = nil
        try await until { !window.isEditing }
        try window.tapRow(1)
        try await until { screen.reading?.key == keys[1] && window.message != nil }
        window.close()
        app.remove()
    }

    /// As when two fingers drag over the list. The system then starts the selection with messages in it.
    @Test func aSelectionThatStartsWithMessagesStaysInTheList() async throws {
        await app.start()
        for _ in 0..<5 {
            let window = try TestWindow(app, .narrow)
            try await until { window.rowCount >= screen.messages.count }
            screen.reading?.selected = [key(1001), key(1002)]
            try await until { window.isEditing }
            try window.tapRow(2)
            try await until { screen.reading?.selected?.count == 3 }
            try await until { window.list != nil && window.message == nil }
            screen.reading?.selected = nil
            window.close()
        }
        app.remove()
    }

    @Test func aSelectionEndsWithTheTabAndTheInbox() async {
        await app.start()
        screen.reading?.selected = [key(1001)]
        screen.tab = .routine
        #expect(screen.readings.values.allSatisfy { !$0.isSelecting })
        screen.reading?.selected = [key(1005)]
        screen.inboxID = InventedContent.inboxIDs[1]
        #expect(screen.readings.values.allSatisfy { !$0.isSelecting })
        app.remove()
    }

    @Test func aMessageThatIsGoneIsNotSelected() async throws {
        await app.start()
        screen.reading?.selected = [key(1001), key(1002)]
        try await delete(1001)
        #expect(screen.selectedMessages.map(\.key) == [key(1002)])
        app.remove()
    }

    // MARK: - All routine messages

    @Test func everythingInRoutineIsMarkedAsRead() async {
        await app.start()
        screen.tab = .routine
        #expect(screen.inbox?.unreadCount(in: .routine) == 2)
        actions.markRead(screen.wholeMailbox)
        await settle()
        #expect(screen.inbox?.unreadCount(in: .routine) == 0)
        #expect(screen.inbox?.unreadCount(in: .important) == 3)
        app.remove()
    }

    @Test func deletingEverythingInRoutineAsksFirst() async throws {
        await app.start()
        screen.tab = .routine
        let count = screen.wholeMailbox.count
        // What is selected does not matter.
        screen.reading?.selected = [key(1005)]
        actions.askToDeleteAll()
        let question = try #require(actions.question)
        #expect(question.keys.count == count && !question.includesHidden)
        #expect(screen.messages.count == count)
        actions.deleteAll(question)
        await settle()
        #expect(screen.messages.isEmpty)
        #expect(screen.inbox?.important.isEmpty == false)
        #expect(actions.heldDeletion?.count == count)
        actions.undoDeletion()
        await settle()
        #expect(screen.messages.count == count)
        app.remove()
    }

    // MARK: - The bar

    /// The bars must never cover the whole list, and the list must end above them.
    @Test(arguments: [TestWindow.Width.narrow, .wide], [DynamicTypeSize.large, .accessibility5])
    func theBarsLeaveRoomForTheList(_ width: TestWindow.Width, _ size: DynamicTypeSize) async throws {
        await app.start()
        app.model.exitDemo = {}
        try await delete(1001)
        actions.cameTooLate = false
        let bars = UIHostingController(
            rootView: BottomBars(screen: screen, reading: screen.reading).environment(app.model).dynamicTypeSize(size))
        let height = bars.sizeThatFits(in: CGSize(width: width.size.width, height: 10_000)).height
        #expect(height > 60 && height < width.size.height * 0.5)
        app.remove()
    }
}
