import ClassAppTriage
import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct MainWindowTests {
    @Test func theAppUsesInventedDataInTests() {
        #expect(InventedMode.isOn)
    }

    @Test func showsTheImportantMessagesOfTheFirstInboxAtFirst() async {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        #expect(window.mailbox == Mailbox(inboxID: InventedContent.inboxIDs[0], kind: .important))
        #expect(!window.messages.isEmpty)
        #expect(window.selection.isEmpty)
        #expect(window.reader.key == nil)
        app.remove()
    }

    @Test func theListHasThePicturesOfTheSenders() async {
        let app = TestApp()
        await app.start()
        #expect(app.model.window.messages.contains { $0.picture != nil })
        app.remove()
    }

    @Test func remembersTheMailbox() async {
        let app = TestApp()
        let mailbox = Mailbox(inboxID: InventedContent.inboxIDs[1], kind: .routine)
        app.model.services.settings.selectedMailbox = mailbox
        await app.start()
        #expect(app.model.window.mailbox == mailbox)
        app.remove()
    }

    @Test func aMailboxThatIsNotOfferedYetIsNotRestored() async {
        let app = TestApp()
        let inbox = InventedContent.inboxIDs[1]
        app.model.services.settings.selectedMailbox = Mailbox(inboxID: inbox, kind: .moments)
        await app.start()
        #expect(app.model.window.mailbox?.kind == (MomentsFeature.isAvailable ? .moments : .important))
        app.remove()
    }

    @Test func aSingleSelectedMessageOpensAndIsRead() async {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        #expect(app.model.services.library.message(key(1001))?.isRead == false)
        window.selection = [key(1001)]
        await window.reader.waitUntilDone()
        await app.model.services.library.reload()
        #expect(window.reader.phase == .shown)
        #expect(app.model.services.library.message(key(1001))?.isRead == true)
        app.remove()
    }

    @Test func severalSelectedMessagesStayUnread() async {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.selection = [key(1001), key(1002)]
        await window.reader.waitUntilDone()
        #expect(window.reader.key == nil)
        #expect(window.selectedMessages.map(\.key) == [key(1001), key(1002)])
        #expect(app.server.openedMessages.contains(1001) == false)
        app.remove()
    }

    @Test func anotherMailboxClearsTheSelection() async {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.selection = [key(1006)]
        window.show(.routine)
        #expect(window.selection.isEmpty)
        app.remove()
    }

    @Test func openingAMessageChoosesItsMailbox() async {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.open(key(1004))
        #expect(window.mailbox?.kind == .routine)
        #expect(window.selection == [key(1004)])
        app.remove()
    }

    @Test func aMessageThatIsGoneLeavesTheSelection() async {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.selection = [key(1006), key(1007)]
        app.server.update { $0.delete(id: 1006, inboxID: InventedContent.inboxIDs[0]) }
        app.model.services.sync.sync()
        await app.model.services.sync.waitUntilDone()
        await app.model.services.library.reload()
        window.followLibrary()
        #expect(window.selection == [key(1007)])
        app.remove()
    }

    @Test func aRuleIsMadeFromTheSelectedMessages() async throws {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.makeRule(from: [])
        #expect(window.ruleDraft == nil)
        window.makeRule(from: [key(1001), key(1006)])
        let draft = try #require(window.ruleDraft)
        #expect(draft.senders == "Secretaria Inventada")
        #expect(draft.labels == "Comunicados")
        #expect(draft.group == .routine)
        app.model.rules.perform(draft.change, undoManager: nil)
        await app.model.services.library.reload()
        #expect(app.model.services.library.message(key(1001))?.triage.category == .routine)
        app.remove()
    }
}
