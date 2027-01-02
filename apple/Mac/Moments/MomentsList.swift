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
        .overlay { if feed.moments.isEmpty { EmptyFeed(feed: feed) } }
        .task(
            id: Occasion(
                isOnline: window.services.sync.isOnline, isSignedIn: window.services.account.state == .signedIn)
        ) { feed.refresh() }
        .onChange(of: feed.moments.map(\.id), initial: true) { _, ids in
            // Looking at a moment has no effect on the server, so the newest one opens by itself.
            if moments.selection.map({ !ids.contains($0) }) ?? true { moments.selection = ids.first }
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
        .accessibilityLabel(Text(verbatim: moment.spokenText(files: files)))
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
