import ClassApp
import SwiftUI
import TriageKit

/// The middle column for the moments of an inbox: a feed that loads more while it is scrolled.
struct MomentsList: View {
    @Bindable var window: MainWindowModel

    var body: some View {
        if let feed = window.momentsFeed {
            VStack(spacing: 0) {
                ActionsNotice(window: window).layoutPriority(1)
                SyncNotice(services: window.services, inbox: window.inbox) { window.isSigningIn = true }.layoutPriority(1)
                MomentsFeedView(window: window, moments: window.moments, feed: feed)
            }
            .navigationTitle(Text(.Mailboxes.moments))
            .navigationSubtitle(Text(verbatim: window.inbox?.inbox.fullname ?? ""))
            // Each inbox starts at its top.
            .id(feed.inboxID)
        }
    }
}

private struct MomentsFeedView: View {
    let window: MainWindowModel
    @Bindable var moments: MomentsModel
    let feed: MomentsFeed

    /// The moments are loaded again when one of these changes.
    private struct Occasion: Equatable {
        var isOnline: Bool
        var isSignedIn: Bool
    }

    var body: some View {
        List(selection: $moments.selection) {
            ForEach(feed.moments) { moment in
                MomentRow(moment: moment, inboxID: feed.inboxID)
                    .tag(moment.id)
            }
            if feed.hasMore {
                MoreMoments(feed: feed)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .selectionDisabled()
            }
        }
        .contextMenu(forSelectionType: Int.self) { ids in
            if let id = ids.first, let moment = feed.moment(id) {
                Button(moment.liked ? .Moments.unlike : .Moments.like) { feed.toggleLike(id) }
                    .disabled(feed.liking.contains(id))
                MomentSharingItems(window: window, moment: moment, inboxID: feed.inboxID)
            }
        }
        .onKeyPress(.space) {
            guard let file = window.preview.target else { return .ignored }
            window.preview.toggle(file)
            return .handled
        }
        .overlay { if feed.moments.isEmpty { emptyFeed } }
        .task(
            id: Occasion(
                isOnline: window.services.sync.isOnline, isSignedIn: window.services.account.state == .signedIn)
        ) { feed.refresh() }
        .onChange(of: feed.moments.map(\.id), initial: true) { _, ids in
            // Looking at a moment has no effect on the server, so the newest one opens by itself.
            if moments.selection.map({ !ids.contains($0) }) ?? true { moments.selection = ids.first }
        }
    }

    @ViewBuilder private var emptyFeed: some View {
        if feed.isRefreshing {
            ProgressView()
        } else if feed.problem != nil {
            ContentUnavailableView {
                Label(.Moments.notLoaded, systemImage: "photo.on.rectangle")
            } actions: {
                Button(.Moments.tryAgain) { feed.refresh() }
            }
        } else if feed.isLoaded {
            ContentUnavailableView(.Moments.none, systemImage: "photo.on.rectangle")
        }
    }
}

/// The last row. It loads older moments as soon as it comes into view.
private struct MoreMoments: View {
    let feed: MomentsFeed

    private struct Occasion: Equatable {
        var count: Int
        var isRefreshing: Bool
    }

    var body: some View {
        if feed.problem != nil, !feed.isLoadingMore {
            Button(.Moments.loadMore) { feed.loadMore() }
        } else {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel(Text(.Moments.loadingMore))
                .task(id: Occasion(count: feed.moments.count, isRefreshing: feed.isRefreshing)) { feed.loadMore() }
        }
    }
}

/// A moment in the feed: a small picture, who posted it, the start of its caption, and what it holds.
struct MomentRow: View {
    let moment: Moment
    let inboxID: Int

    var body: some View {
        let files = moment.files(inboxID: inboxID)
        let caption = moment.captionText
        HStack(alignment: .top, spacing: 10) {
            if let first = files.first { MomentThumbnail(file: first, count: files.count) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: moment.entity?.fullname ?? "")
                        .fontWeight(.medium)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let date = moment.created { AgeText(date: date) }
                }
                if !caption.isEmpty {
                    Text(verbatim: caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if moment.likes > 0 {
                    Label {
                        Text(moment.likes, format: .number)
                    } icon: {
                        Image(systemName: moment.liked ? "heart.fill" : "heart")
                            .foregroundStyle(moment.liked ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    }
                    .labelStyle(CompactLabelStyle())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenText(files, caption)))
    }

    /// The whole row in one sentence, for VoiceOver.
    private func spokenText(_ files: [MomentFile], _ caption: String) -> String {
        var parts = [moment.entity?.fullname ?? "", caption]
        if let date = moment.created { parts.append(date.formatted(.relative(presentation: .named))) }
        let videos = files.count(where: \.isVideo)
        if files.count > videos { parts.append(String(localized: .Moments.photos(count: files.count - videos))) }
        if videos > 0 { parts.append(String(localized: .Moments.videos(count: videos))) }
        if moment.likes > 0 { parts.append(String(localized: .Moments.likes(count: moment.likes))) }
        if moment.liked { parts.append(String(localized: .Moments.liked)) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}

/// The small picture of a row, with a mark for a video and the number of files.
private struct MomentThumbnail: View {
    let file: MomentFile
    let count: Int

    var body: some View {
        FilePicture(file: file.thumbnail, maxPixels: 320) { image, _ in
            image.resizable().scaledToFill()
        } placeholder: { _ in
            Image(systemName: file.isVideo ? "video" : "photo")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
        .frame(width: 72, height: 72)
        .clipShape(.rect(cornerRadius: 6))
        .overlay(alignment: .bottomTrailing) {
            if count > 1 || file.isVideo {
                HStack(spacing: 3) {
                    Image(systemName: file.isVideo ? "play.fill" : "photo.on.rectangle")
                    if count > 1 { Text(count, format: .number) }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.black.opacity(0.6), in: .capsule)
                .padding(4)
            }
        }
    }
}

extension Moment {
    /// The caption without styles, in one line per paragraph.
    var captionText: String {
        MessageBody(parsing: content ?? "").parts.compactMap { part in
            if case .text(let text) = part { String(text.characters) } else { nil }
        }.joined(separator: "\n")
    }
}
