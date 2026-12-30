import ClassApp
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

@MainActor
struct MomentsTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()
    private let tokens = MemoryTokenStore(InventedServer.signedIn)

    private func start() async -> TriageServices {
        let services = workspace.services(server, tokenStore: tokens)
        await services.startAndSync()
        return services
    }

    private func loadedFeed(_ services: TriageServices) async -> MomentsFeed {
        let feed = services.moments.feed(inboxID: firstInbox)
        feed.refresh()
        await feed.waitUntilDone()
        return feed
    }

    /// Waits until the server has answered a like.
    private func waitForLikes(_ feed: MomentsFeed) async throws {
        for _ in 0..<500 where !feed.liking.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(feed.liking.isEmpty)
    }

    // MARK: - Pages

    @Test func loadsPagesNewestFirst() async throws {
        let feed = await loadedFeed(await start())
        let all = server.content { $0.moments.filter { $0.inboxID == firstInbox }.map(\.id) }
        #expect(all.count > 40)
        #expect(feed.moments.map(\.id) == Array(all.prefix(20)))
        #expect(feed.hasMore)

        while feed.hasMore {
            feed.loadMore()
            await feed.waitUntilDone()
        }
        #expect(feed.moments.map(\.id) == all)
        let dates = feed.moments.compactMap(\.created)
        #expect(dates.count == all.count && dates == dates.sorted(by: >))
    }

    @Test func aMomentThatArrivesBetweenTwoPagesIsNotShownTwice() async throws {
        let feed = await loadedFeed(await start())
        server.update { content in
            var new = content.moments[0]
            new.id = 5000
            new.created = .now
            content.moments.insert(new, at: 0)
        }
        feed.loadMore()
        await feed.waitUntilDone()
        #expect(feed.moments.count == 39)
        #expect(Set(feed.moments.map(\.id)).count == feed.moments.count)

        // The next load from the start has the new one, and as many others as before.
        feed.refresh()
        await feed.waitUntilDone()
        #expect(feed.moments.first?.id == 5000)
        #expect(feed.moments.count >= 39)
    }

    @Test func aPageOfKnownMomentsIsSkipped() async throws {
        let feed = await loadedFeed(await start())
        server.update { content in
            for number in 0..<20 {
                var new = content.moments[0]
                new.id = 5000 + number
                content.moments.insert(new, at: 0)
            }
        }
        feed.loadMore()
        await feed.waitUntilDone()
        #expect(feed.moments.count == 40)
    }

    @Test func loadingDoesNotMarkMomentsAsRead() async {
        _ = await loadedFeed(await start())
        #expect(server.openedMessages.allSatisfy { $0 < 3000 })
        #expect(!server.operations.contains("updateRecipientInBatch"))
    }

    // MARK: - Likes

    @Test func aLikeShowsAtOnceAndIsSent() async throws {
        let feed = await loadedFeed(await start())
        feed.toggleLike(3001)
        #expect(feed.moment(3001)?.liked == true)
        #expect(feed.moment(3001)?.likes == 13)
        try await waitForLikes(feed)
        #expect(feed.likeProblem == nil)
        #expect(server.content { $0.moments[0].isLiked })

        feed.toggleLike(3001)
        #expect(feed.moment(3001)?.likes == 12)
        try await waitForLikes(feed)
        #expect(!server.content { $0.moments[0].isLiked })
    }

    @Test func aRefusedLikeGoesBack() async throws {
        let feed = await loadedFeed(await start())
        server.behavior.rejectsChanges = true
        feed.toggleLike(3001)
        #expect(feed.moment(3001)?.liked == true)
        try await waitForLikes(feed)
        #expect(feed.moment(3001)?.liked == false)
        #expect(feed.moment(3001)?.likes == 12)
        #expect(
            feed.likeProblem == .init(momentID: 3001, problem: .server("Rejeitado pelo servidor inventado")))
    }

    @Test func aLikeWithoutAConnectionIsNotSent() async throws {
        let services = await start()
        let feed = await loadedFeed(services)
        server.behavior.isOffline = true
        for _ in 0..<500 where services.sync.isOnline { try await Task.sleep(for: .milliseconds(5)) }
        feed.toggleLike(3001)
        #expect(feed.moment(3001)?.liked == false)
        #expect(feed.liking.isEmpty)
        #expect(feed.likeProblem == .init(momentID: 3001, problem: .noConnection))
        #expect(!server.operations.contains("createReaction"))
    }

    // MARK: - Without a connection

    @Test func theFirstMomentsAndTheirPicturesAreKept() async throws {
        let services = await start()
        let feed = await loadedFeed(services)
        let picture = try #require(feed.moment(3001)?.files(inboxID: firstInbox).first?.thumbnail)
        _ = try await services.files.url(of: picture)

        server.behavior.isOffline = true
        let later = workspace.services(server, tokenStore: tokens)
        await later.startAndSync()
        let stored = await loadedFeed(later)
        #expect(stored.isLoaded)
        #expect(stored.moments == feed.moments)
        #expect(stored.problem == .noConnection)
        #expect(later.files.cachedURL(of: picture) != nil)
    }

    @Test func logoutDeletesTheMomentsAndTheirFiles() async throws {
        let services = await start()
        let feed = await loadedFeed(services)
        let picture = try #require(feed.moment(3001)?.files(inboxID: firstInbox).first?.thumbnail)
        _ = try await services.files.url(of: picture)
        #expect(try await services.store.moments(inboxID: firstInbox)?.isEmpty == false)

        // This answer arrives after the logout.
        server.behavior.delay = .milliseconds(100)
        feed.refresh()
        try await services.signOut()
        await feed.waitUntilDone()
        #expect(feed.moments.isEmpty)
        #expect(try await services.store.moments(inboxID: firstInbox) == nil)
        #expect(services.files.cachedURL(of: picture) == nil)
        #expect(services.moments.feed(inboxID: firstInbox) !== feed)
    }

    @Test func thePicturesOfOldMomentsAreDeletedAtTheNextStart() async throws {
        let services = await start()
        let feed = await loadedFeed(services)
        while feed.hasMore {
            feed.loadMore()
            await feed.waitUntilDone()
        }
        let old = try #require(feed.moments.last?.files(inboxID: firstInbox).first?.thumbnail)
        let new = try #require(feed.moments.first?.files(inboxID: firstInbox).first?.thumbnail)
        for file in [old, new] { _ = try await services.files.url(of: file) }

        let later = workspace.services(server, tokenStore: tokens)
        await later.startAndSync()
        _ = await loadedFeed(later)
        #expect(later.files.cachedURL(of: old) == nil)
        #expect(later.files.cachedURL(of: new) != nil)
    }

    // MARK: - Files

    @Test func aMomentUsesSmallPicturesUntilTheLargeOnesAreNeeded() async throws {
        let feed = await loadedFeed(await start())
        let photo = try #require(feed.moment(3001)?.files(inboxID: firstInbox).first)
        #expect(!photo.isVideo)
        #expect(photo.thumbnail?.url.lastPathComponent == "small-photo-garden.jpg")
        #expect(photo.file.url.lastPathComponent == "photo-garden.jpg")
        let video = try #require(feed.moment(3002)?.files(inboxID: firstInbox).first)
        #expect(video.isVideo)
        #expect(video.file.name == "clip.mp4")
        #expect(video.thumbnail != nil)
    }

    @Test func aFileWithoutANameGetsOne() {
        let moment = Moment(
            id: 1,
            medias: [
                MomentMedia(id: 1, mimetype: "image/png", uri: "https://example.com/1"),
                MomentMedia(id: 2, mimetype: "video/mp4", uri: "https://example.com/2", origName: "Festa"),
                MomentMedia(id: 3, mimetype: "image/png"),
            ])
        let files = moment.files(inboxID: 1)
        #expect(files.map(\.file.name) == ["Photo 1.png", "Festa.mp4"])
        #expect(files[1].thumbnail == nil)
    }
}
