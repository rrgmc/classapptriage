import ClassApp
import QuickLook
import SwiftUI
import TriageKit

/// The photos and videos of an inbox: the feed and the open moment, side by side in a wide window, and one after the
/// other in a narrow one.
struct MomentsTab: View {
    let screen: MainScreenModel
    @State private var barsHeight: CGFloat = 0

    var body: some View {
        @Bindable var moments = screen.moments
        @Bindable var preview = screen.moments.preview
        NavigationSplitView(preferredCompactColumn: $moments.column) {
            // The same frame as that of the messages: see `ReadingSplit`.
            NavigationStack {
                MomentsList(screen: screen, moments: moments)
                    .toolbar { SettingsToolbarItem(screen: screen) }
                    .safeAreaPadding(.bottom, barsHeight)
            }
            .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 420)
        } detail: {
            MomentScreen(screen: screen)
                .toolbarTitleDisplayMode(.inline)
                .safeAreaPadding(.bottom, barsHeight)
        }
        .navigationSplitViewStyle(.balanced)
        .overlay(alignment: .bottom) {
            BottomBars(screen: screen).onGeometryChange(for: CGFloat.self, of: \.size.height) { barsHeight = $0 }
        }
        .quickLookPreview($preview.shown, in: preview.urls)
        // The tab stays alive behind another one, and its video would go on.
        .onChange(of: screen.tab) { if screen.tab != .moments { moments.stopVideo() } }
    }
}

/// The feed, which loads more while it is scrolled. Pulling it down looks for new moments.
private struct MomentsList: View {
    let screen: MainScreenModel
    @Bindable var moments: MomentsModel
    private var services: TriageServices { screen.services }

    /// The moments are loaded again when one of these changes.
    private struct Occasion: Equatable {
        var inboxID: Int?
        var isOnline: Bool
        var isSignedIn: Bool
    }

    var body: some View {
        let feed = screen.momentsFeed
        List(selection: $moments.selection) {
            Section {
                SyncNotice(services: services, inbox: screen.inbox) { screen.isSigningIn = true }
                    .selectionDisabled()
                if let feed {
                    if feed.moments.isEmpty {
                        EmptyFeed(feed: feed)
                            .frame(maxWidth: .infinity, minHeight: 320)
                            .listRowSeparator(.hidden)
                            .selectionDisabled()
                    } else {
                        ForEach(feed.moments) { moment in
                            MomentCard(moment: moment, feed: feed, isOpen: moment.id == moments.selection) {
                                moments.selection = moment.id
                            }
                            .contextMenu {
                                LikeButton(moment: moment, feed: feed)
                                MomentSharingItems(sharing: screen.sharing, moment: moment, inboxID: feed.inboxID)
                            }
                        }
                        if feed.hasMore {
                            MoreMoments(feed: feed)
                                .buttonStyle(.bordered)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .listRowSeparator(.hidden)
                                .selectionDisabled()
                        }
                    }
                }
            }
            .listSectionSeparator(.hidden, edges: .top)
        }
        .listStyle(.plain)
        // Each inbox starts at its top.
        .id(screen.inboxID)
        .refreshable {
            services.sync.sync()
            await services.sync.waitUntilDone()
            feed?.refresh()
            await feed?.waitUntilDone()
        }
        .navigationTitle(Text(MailboxKind.moments.title))
        .modifier(InboxTitle(screen: screen))
        .task(
            id: Occasion(
                inboxID: screen.inboxID, isOnline: services.sync.isOnline,
                isSignedIn: services.account.state == .signedIn)
        ) { feed?.refresh() }
        .onChange(of: feed?.moments.map(\.id)) { _, ids in
            // A moment that is gone is closed.
            if let open = moments.selection, ids?.contains(open) != true { moments.selection = nil }
        }
    }
}

/// A moment in the feed: who posted it, its first photo or video, the start of its caption, and its likes.
private struct MomentCard: View {
    let moment: Moment
    let feed: MomentsFeed
    /// Whether it is open next to the feed.
    let isOpen: Bool
    let open: () -> Void

    var body: some View {
        let files = moment.files(inboxID: feed.inboxID)
        let caption = moment.captionText
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                MomentAuthor(moment: moment) { if let date = moment.created { AgeText(date: date) } }
                if let first = files.first { FeedPicture(file: first, count: files.count) }
                if !caption.isEmpty { Text(verbatim: caption).font(.subheadline).lineLimit(3) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: moment.spokenText(files: files)))
            .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, open)
            MomentLikes(moment: moment, feed: feed)
        }
        .padding(.vertical, 8)
    }
}

/// The picture and the name of who posted a moment. With the largest letters, the picture leaves its place to the words.
struct MomentAuthor<Detail: View>: View {
    let moment: Moment
    @ViewBuilder let detail: Detail
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters
    @ScaledMetric(relativeTo: .headline) private var pictureSize = 36

    var body: some View {
        let name = moment.entity?.fullname ?? ""
        HStack(spacing: 12) {
            if !hasLargestLetters {
                PersonPicture(name: name, picture: moment.entity.flatMap(RemoteFile.init(pictureOf:)), size: pictureSize)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).font(.headline)
                detail
            }
        }
    }
}

/// The heart, the number of likes, and why a like was not sent.
struct MomentLikes: View {
    let moment: Moment
    let feed: MomentsFeed

    private var problem: SyncProblem? {
        feed.likeProblem.flatMap { $0.momentID == moment.id ? $0.problem : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                LikeButton(moment: moment, feed: feed)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                if moment.likes > 0 { Text(.Moments.likes(count: moment.likes)).foregroundStyle(.secondary) }
            }
            if let problem { LikeProblemLabel(problem: problem) }
        }
        .font(.subheadline)
        .onChange(of: problem) {
            if let problem { AccessibilityNotification.Announcement(String(localized: problem.likeText)).post() }
        }
    }
}

/// The first photo or video in the feed. A very tall one is cut there, so that it does not fill the screen.
private struct FeedPicture: View {
    let file: MomentFile
    let count: Int

    var body: some View {
        MediaFrame(file: file, ratio: min(max(file.aspectRatio ?? 4.0 / 3, 0.8), 1.91)) {
            if file.isVideo { SmallPicture(file: file) } else {
                FilePicture(file: file.file, maxPixels: 1290) { image, _ in
                    image.resizable().scaledToFill()
                } placeholder: { _ in
                    SmallPicture(file: file)
                }
            }
        }
        .overlay {
            if file.isVideo {
                Image(systemName: "play.fill")
                    .font(.title)
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(.black.opacity(0.5), in: .circle)
            }
        }
        .overlay(alignment: .topTrailing) {
            if count > 1 {
                Label { Text(count, format: .number) } icon: { Image(systemName: "photo.on.rectangle") }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.6), in: .capsule)
                    .padding(8)
            }
        }
    }
}
