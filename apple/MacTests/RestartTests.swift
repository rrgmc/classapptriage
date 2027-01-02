import AppKit
import InventedClassApp
import SwiftUI
import Testing
import TriageKit

@testable import ClassAppTriageMac

/// What the window shows after the start, until somebody clicks in it.
@MainActor
struct RestartTests {
    private let title = String(localized: MailboxKind.important.title)

    /// The window of an app that starts, and its title once the messages are there.
    private func titleAfterStart(of model: AppModel) async throws -> String {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.titled, .resizable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(
            rootView: MainWindow(window: model.window).environment(model))
        window.orderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(50))
        await model.services.start()
        await model.services.sync.waitUntilDone()
        for _ in 0..<50 where window.title != title { try await Task.sleep(for: .milliseconds(20)) }
        return window.title
    }

    /// The title and the list come from the same view. It sometimes stayed as it was without a mailbox, so this tries
    /// several times.
    @Test func theWindowShowsTheStoredMessages() async throws {
        let app = TestApp()
        await app.start()
        for _ in 0..<10 {
            let restarted = AppModel(environment: app.environment)
            #expect(try await titleAfterStart(of: restarted) == title)
        }
        app.remove()
    }

    @Test func theWindowShowsTheFirstMessages() async throws {
        let app = TestApp()
        #expect(try await titleAfterStart(of: app.model) == title)
        app.remove()
    }

    @Test func theMailboxIsSelectedBeforeTheWindowShowsMessages() async {
        let app = TestApp()
        await app.start()
        let restarted = AppModel(environment: app.environment)
        await restarted.services.library.reload()
        #expect(restarted.services.account.state == .starting)
        #expect(restarted.window.mailbox == Mailbox(inboxID: InventedContent.inboxIDs[0], kind: .important))
        #expect(!restarted.window.messages.isEmpty)
        app.remove()
    }
}
