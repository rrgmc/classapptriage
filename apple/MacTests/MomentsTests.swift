import AppKit
import ClassApp
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct MomentsTests {
    private func openMoments(_ app: TestApp) async throws -> MomentsFeed {
        await app.start()
        app.model.window.show(.moments)
        let feed = try #require(app.model.window.momentsFeed)
        feed.refresh()
        await feed.waitUntilDone()
        return feed
    }

    @Test func eachInboxHasItsMoments() async throws {
        let app = TestApp()
        let feed = try await openMoments(app)
        #expect(feed.moments.first?.id == 3001)
        app.model.window.mailbox = Mailbox(inboxID: InventedContent.inboxIDs[1], kind: .moments)
        #expect(app.model.window.momentsFeed !== feed)
        #expect(app.model.window.momentsFeed?.inboxID == InventedContent.inboxIDs[1])
        app.model.window.show(.important)
        #expect(app.model.window.momentsFeed == nil)
        app.remove()
    }

    @Test func aSyncLoadsTheMomentsOnTheScreen() async throws {
        let app = TestApp()
        let feed = try await openMoments(app)
        app.server.update { content in
            var new = content.moments[0]
            new.id = 5000
            content.moments.insert(new, at: 0)
        }
        app.model.services.sync.sync()
        await app.model.services.sync.waitUntilDone()
        await feed.waitUntilDone()
        #expect(feed.moments.first?.id == 5000)
        app.remove()
    }

    @Test func commandsActOnTheSelectedPhoto() async throws {
        let app = TestApp()
        _ = try await openMoments(app)
        let window = app.model.window
        window.moments.selection = 3001
        #expect(window.openMomentFiles.count == 3)
        #expect(window.targetMomentFile?.file == window.openMomentFiles[0].file)
        window.preview.selected = window.openMomentFiles[2].file
        #expect(window.targetMomentFile?.file == window.openMomentFiles[2].file)

        window.moments.selection = 3002
        #expect(window.preview.selected == nil)
        #expect(window.targetMomentFile?.isVideo == true)
        window.show(.important)
        #expect(window.moments.selection == nil && window.openMoment == nil)
        app.remove()
    }

    @Test func commandsForMessagesDoNothingInTheMoments() async throws {
        let app = TestApp()
        await app.start()
        let window = app.model.window
        window.open(key(1002))
        await window.reader.waitUntilDone()
        #expect(window.sharedMessage != nil)
        window.show(.moments)
        await window.reader.waitUntilDone()
        #expect(window.selectedMessages.isEmpty && !window.hasMailboxActions)
        #expect(window.sharedMessage == nil)
        app.remove()
    }

    @Test func aVideoPlaysFromThisMacAndStopsWithItsMoment() async throws {
        let app = TestApp()
        _ = try await openMoments(app)
        let window = app.model.window
        window.moments.selection = 3002
        let video = try #require(window.targetMomentFile).file
        window.moments.play(video)
        #expect(window.moments.video?.phase == .loading)
        for _ in 0..<500 where window.moments.video?.phase == .loading { try await Task.sleep(for: .milliseconds(10)) }
        let url = try #require(app.model.services.files.cachedURL(of: video))
        #expect(window.moments.video?.phase == .playing(url))
        window.moments.selection = 3001
        #expect(window.moments.video == nil)
        app.remove()
    }

    @Test func aVideoThatWasNotLoadedNeedsAConnection() async throws {
        let app = TestApp()
        _ = try await openMoments(app)
        let window = app.model.window
        window.moments.selection = 3002
        app.server.behavior.isOffline = true
        window.moments.play(try #require(window.targetMomentFile).file)
        for _ in 0..<500 where window.moments.video?.phase == .loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(window.moments.video?.phase == .failed)
        app.remove()
    }

    @Test func aMomentIsSharedWithoutItsCaption() async throws {
        let app = TestApp()
        let feed = try await openMoments(app)
        let moment = try #require(feed.moment(3001))
        let files = moment.files(inboxID: feed.inboxID).map(\.file)
        let shareable = try await app.model.window.sharing.prepare(files, title: moment.entity?.fullname ?? "")
        #expect(shareable.text == nil)
        #expect(shareable.files.map(\.lastPathComponent) == ["photo-garden.jpg", "photo-park.jpg", "photo-library.jpg"])
        #expect(!shareable.title.contains("pintura"))
        app.remove()
    }
}
