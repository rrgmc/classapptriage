import ClassApp
import Foundation
import Observation

/// The moments of one inbox, newest first: the stored ones at once, and then what the server has now.
///
/// Loading them does not mark them as read on the server.
@MainActor @Observable
public final class MomentsFeed {
    /// Why a like was not sent.
    public struct LikeProblem: Equatable, Sendable {
        public var momentID: Int
        public var problem: SyncProblem
    }

    /// How many moments one step of scrolling loads.
    static let pageSize = 20
    /// How many of the first moments are kept for reading without a connection.
    static let storedMoments = 40

    public let inboxID: Int
    public private(set) var moments: [Moment] = []
    /// False until the moments were loaded, or read from this device.
    public private(set) var isLoaded = false
    /// Whether the server has older moments than these.
    public private(set) var hasMore = false
    /// The list is being loaded again from its start.
    public private(set) var isRefreshing = false
    public private(set) var isLoadingMore = false
    /// Why the last load failed.
    public private(set) var problem: SyncProblem?
    /// The moments whose like is being sent.
    public private(set) var liking: Set<Int> = []
    public private(set) var likeProblem: LikeProblem?

    @ObservationIgnored private let context: OnlineContext
    @ObservationIgnored private let files: FileCache
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var refreshesAgain = false
    /// Where the next page starts on the server.
    @ObservationIgnored private var nextOffset = 0
    /// The moments whose like changed while a load was running. Its answer may be older.
    @ObservationIgnored private var changedLikes: Set<Int> = []
    @ObservationIgnored private var hasRemovedOldFiles = false
    @ObservationIgnored private var isClosed = false

    init(inboxID: Int, context: OnlineContext, files: FileCache) {
        self.inboxID = inboxID
        self.context = context
        self.files = files
    }

    public func moment(_ id: Int) -> Moment? { moments.first { $0.id == id } }

    // MARK: - Loading

    /// Loads the moments again. As many are loaded as are shown, so that the list keeps its place.
    public func refresh() {
        if task != nil {
            refreshesAgain = true
            return
        }
        isRefreshing = true
        start { feed in
            repeat {
                feed.refreshesAgain = false
                await feed.reload()
            } while feed.refreshesAgain && !feed.isClosed
        }
    }

    /// Loads the next older moments, if there are any.
    public func loadMore() {
        guard hasMore, task == nil else { return }
        isLoadingMore = true
        start { feed in
            await feed.loadNextPage()
            if feed.refreshesAgain, !feed.isClosed {
                feed.refreshesAgain = false
                await feed.reload()
            }
        }
    }

    /// Waits for the running load, if there is one.
    public func waitUntilDone() async { await task?.value }

    /// Drops everything. The answers that are still on their way are ignored.
    func close() {
        isClosed = true
        task?.cancel()
        moments = []
        isLoaded = false
        hasMore = false
    }

    private func start(_ work: @escaping (MomentsFeed) async -> Void) {
        task = Task {
            await work(self)
            task = nil
            isRefreshing = false
            isLoadingMore = false
        }
    }

    private func reload() async {
        if !isLoaded, let stored = try? await context.store.moments(inboxID: inboxID), !isClosed {
            moments = stored
            isLoaded = true
        }
        await load { [self] client in
            let wanted = max(Self.pageSize, moments.count)
            var loaded: [Moment] = []
            var known: Set<Int> = []
            var offset = 0
            var hasMore = true
            while hasMore, loaded.count < wanted {
                let limit = min(max(wanted - loaded.count, Self.pageSize), 40)
                let page = try await client.momentsPage(entityID: inboxID, limit: limit, offset: offset)
                loaded += page.moments.filter { known.insert($0.id).inserted }
                offset += page.moments.count
                hasMore = page.pageInfo.hasNextPage && !page.moments.isEmpty
            }
            if isClosed { return }
            moments = loaded.map(keepingChangedLike)
            nextOffset = offset
            self.hasMore = hasMore
            isLoaded = true
            await store()
            await removeOldFiles()
        }
    }

    private func loadNextPage() async {
        await load { [self] client in
            var added = 0
            // A moment that arrives between two pages moves another one into both.
            while hasMore, added == 0 {
                let page = try await client.momentsPage(entityID: inboxID, limit: Self.pageSize, offset: nextOffset)
                if isClosed { return }
                let known = Set(moments.map(\.id))
                let new = page.moments.filter { !known.contains($0.id) }
                moments += new
                added = new.count
                nextOffset += page.moments.count
                hasMore = page.pageInfo.hasNextPage && !page.moments.isEmpty
            }
            await store()
        }
    }

    private func load(_ step: (ClassAppClient) async throws -> Void) async {
        changedLikes = liking
        do {
            try await step(try context.client())
            if !isClosed { problem = nil }
        } catch {
            if !isClosed { problem = context.problem(error) }
        }
    }

    private func store() async {
        if !isClosed { try? await context.store.save(Array(moments.prefix(Self.storedMoments)), inboxID: inboxID) }
    }

    /// Deletes the files of the moments that are no longer stored, once in a run of the app.
    private func removeOldFiles() async {
        if hasRemovedOldFiles || isClosed { return }
        hasRemovedOldFiles = true
        await files.removeFiles(
            in: .moments(inboxID: inboxID),
            except: Set(moments.map { .moment($0.id, inboxID: inboxID) }))
    }

    // MARK: - Likes

    /// Likes a moment or takes the like back. The change shows at once, and goes back when the server
    /// does not take it. Without a connection, nothing is sent.
    public func toggleLike(_ id: Int) {
        guard let moment = moment(id), !liking.contains(id) else { return }
        likeProblem = nil
        guard context.isOnline else {
            likeProblem = LikeProblem(momentID: id, problem: .noConnection)
            return
        }
        let liked = !moment.liked
        show(liked: liked, of: id)
        liking.insert(id)
        changedLikes.insert(id)
        // The task belongs to nobody, so that nothing cancels a request that was sent.
        Task {
            do {
                try await context.client().setMomentLiked(entityID: inboxID, momentID: id, liked: liked)
            } catch {
                if isClosed { return }
                show(liked: !liked, of: id)
                likeProblem = LikeProblem(momentID: id, problem: context.problem(error))
            }
            liking.remove(id)
            await store()
        }
    }

    private func show(liked: Bool, of id: Int) {
        guard let index = moments.firstIndex(where: { $0.id == id }), moments[index].liked != liked else { return }
        moments[index].liked = liked
        moments[index].likes = max(moments[index].likes + (liked ? 1 : -1), 0)
    }

    private func keepingChangedLike(_ loaded: Moment) -> Moment {
        guard changedLikes.contains(loaded.id), let shown = moment(loaded.id) else { return loaded }
        var moment = loaded
        moment.liked = shown.liked
        moment.likes = shown.likes
        return moment
    }
}

/// The feeds of the account's inboxes.
@MainActor
public final class MomentsLibrary {
    private var feeds: [Int: MomentsFeed] = [:]
    private let context: OnlineContext
    private let files: FileCache

    init(context: OnlineContext, files: FileCache) {
        self.context = context
        self.files = files
    }

    /// The feed of an inbox. It is empty until ``MomentsFeed/refresh()``.
    public func feed(inboxID: Int) -> MomentsFeed {
        if let feed = feeds[inboxID] { return feed }
        let feed = MomentsFeed(inboxID: inboxID, context: context, files: files)
        feeds[inboxID] = feed
        return feed
    }

    /// Forgets every feed, on logout.
    func reset() {
        for feed in feeds.values { feed.close() }
        feeds = [:]
    }
}

extension FileOwner {
    /// Every moment of an inbox.
    static func moments(inboxID: Int) -> FileOwner { FileOwner(path: "moments/\(inboxID)") }

    /// The photos and videos of a moment.
    static func moment(_ id: Int, inboxID: Int) -> FileOwner { FileOwner(path: "moments/\(inboxID)/\(id)") }
}
