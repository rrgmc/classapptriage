import ClassApp
import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageiOS

@MainActor @Suite(.serialized)
struct MomentsTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }

    private func openMoments() async throws -> MomentsFeed {
        await app.start()
        screen.tab = .moments
        let feed = try #require(screen.momentsFeed)
        feed.refresh()
        await feed.waitUntilDone()
        return feed
    }

    @Test func eachInboxHasItsMoments() async throws {
        let feed = try await openMoments()
        #expect(feed.moments.first?.id == 3001)
        screen.moments.selection = 3001
        #expect(screen.openMoment?.id == 3001)
        screen.inboxID = InventedContent.inboxIDs[1]
        #expect(screen.momentsFeed !== feed && screen.momentsFeed?.inboxID == InventedContent.inboxIDs[1])
        #expect(screen.moments.selection == nil)
        app.remove()
    }

    @Test func aSyncLoadsTheMomentsOnTheScreen() async throws {
        let feed = try await openMoments()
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

    @Test func aNarrowWindowGoesFromTheFeedToTheMomentAndBack() async throws {
        _ = try await openMoments()
        let window = try TestWindow(app, .narrow)
        try await until { window.list != nil && window.message == nil }
        screen.moments.selection = 3001
        try await until { window.message != nil && window.list == nil }
        try window.goBack()
        try await until { window.list != nil && screen.moments.selection == nil }
        window.close()
        app.remove()
    }

    @Test func aWideWindowShowsTheFeedNextToTheMoment() async throws {
        _ = try await openMoments()
        let window = try TestWindow(app, .wide)
        screen.moments.selection = 3001
        try await until { window.list != nil && window.message != nil }
        window.close()
        app.remove()
    }

    @Test func aVideoPlaysFromThisIPhoneAndStopsWithItsMoment() async throws {
        let feed = try await openMoments()
        screen.moments.selection = 3002
        let files = try #require(screen.openMoment).files(inboxID: feed.inboxID)
        let video = try #require(files.first { $0.isVideo }).file
        screen.moments.play(video)
        #expect(screen.moments.video?.phase == .loading)
        try await until { screen.moments.video?.phase != .loading }
        let url = try #require(app.model.services.files.cachedURL(of: video))
        #expect(screen.moments.video?.phase == .playing(url))
        screen.moments.selection = nil
        #expect(screen.moments.video == nil)

        // A video that is on the iPhone also plays without a connection.
        app.server.behavior.isOffline = true
        screen.moments.play(video)
        try await until { screen.moments.video?.phase == .playing(url) }
        app.remove()
    }

    @Test func withoutAConnectionTheFeedStaysAndALikeIsNotSent() async throws {
        let feed = try await openMoments()
        app.server.behavior.isOffline = true
        feed.refresh()
        await feed.waitUntilDone()
        let before = try #require(feed.moment(3001))
        feed.toggleLike(3001)
        try await until { feed.likeProblem != nil && feed.liking.isEmpty }
        #expect(feed.likeProblem?.momentID == 3001 && feed.likeProblem?.problem == .noConnection)
        #expect(feed.moment(3001)?.liked == before.liked && feed.moment(3001)?.likes == before.likes)

        // Nothing is sent by itself later.
        app.server.behavior.isOffline = false
        app.model.services.sync.sync()
        await app.sync()
        await feed.waitUntilDone()
        #expect(feed.moment(3001)?.liked == before.liked)
        app.remove()
    }

    @Test func logoutClosesTheMoment() async throws {
        _ = try await openMoments()
        screen.moments.selection = 3001
        try await app.model.services.signOut()
        screen.followLibrary()
        #expect(screen.moments.selection == nil && screen.openMoment == nil)
        app.remove()
    }
}
