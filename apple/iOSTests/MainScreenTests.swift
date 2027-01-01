import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageiOS

@MainActor
struct MainScreenTests {
    private let first = InventedContent.inboxIDs[0]
    private let second = InventedContent.inboxIDs[1]

    @Test func theAppUsesInventedDataInTests() {
        #expect(InventedMode.isOn)
    }

    @Test func showsTheImportantMessagesOfTheFirstInboxAtFirst() async {
        let app = TestApp()
        await app.start()
        #expect(app.model.screen.tab == .important)
        #expect(app.model.screen.inboxID == first)
        #expect(app.model.screen.inbox?.important.isEmpty == false)
        app.remove()
    }

    @Test func remembersTheTabAndTheInbox() async {
        let app = TestApp()
        await app.start()
        app.model.screen.inboxID = second
        app.model.screen.tab = .routine

        let restarted = MainScreenModel(services: app.model.services)
        restarted.followLibrary()
        #expect(restarted.inboxID == second)
        #expect(restarted.tab == .routine)
        app.remove()
    }

    @Test func theSearchIsNotRemembered() async {
        let app = TestApp()
        await app.start()
        app.model.screen.tab = .routine
        app.model.screen.tab = .search
        #expect(app.model.services.settings.selectedMailbox == Mailbox(inboxID: first, kind: .routine))
        app.remove()
    }

    @Test func anInboxThatIsGoneIsNotRestored() async {
        let app = TestApp()
        app.model.services.settings.selectedMailbox = Mailbox(inboxID: 1, kind: .routine)
        await app.start()
        #expect(app.model.screen.inboxID == first)
        #expect(app.model.screen.tab == .important)
        app.remove()
    }

    @Test func everyMailboxHasATab() {
        for kind in MailboxKind.allCases { #expect(AppTab(kind).kind == kind) }
        #expect(AppTab.search.kind == nil)
    }
}
