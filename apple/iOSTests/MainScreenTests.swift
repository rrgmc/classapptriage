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

    @Test(arguments: [true, false])
    func everythingClosesWithTheInboxAndAfterALogout(isLogout: Bool) async throws {
        let app = TestApp()
        await app.start()
        let screen = app.model.screen
        let feed = try #require(screen.momentsFeed)
        feed.refresh()
        await feed.waitUntilDone()
        screen.open(key(1002))
        await screen.reading?.reader.waitUntilDone()
        let message = try #require(app.model.services.library.message(key(1002)))
        screen.ruleDraft = RuleDraft(from: [message])
        screen.readings[.routine]?.selected = [key(1005)]
        screen.moments.selection = 3001
        screen.sharing.share(message, as: .text)
        await screen.sharing.waitUntilDone()
        #expect(screen.openMoment != nil && screen.sharing.shared != nil)

        if isLogout { screen.reset() } else { screen.inboxID = second }
        #expect(screen.readings.values.allSatisfy { $0.key == nil && !$0.isSelecting })
        #expect(screen.moments.selection == nil && screen.ruleDraft == nil && screen.sharing.shared == nil)
        app.remove()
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
