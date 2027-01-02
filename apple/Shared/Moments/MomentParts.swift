import ClassApp
import SwiftUI
import TriageKit

extension Moment {
    /// The caption without styles, in one line per paragraph.
    var captionText: String {
        MessageBody(parsing: content ?? "").parts.compactMap { part in
            if case .text(let text) = part { String(text.characters) } else { nil }
        }.joined(separator: "\n")
    }

    /// Who posted it, its caption, and what it holds, in one sentence, for VoiceOver.
    func spokenText(files: [MomentFile]) -> String {
        var parts = [entity?.fullname ?? "", captionText]
        if let date = created { parts.append(date.formatted(.relative(presentation: .named))) }
        let videos = files.count(where: \.isVideo)
        if files.count > videos { parts.append(String(localized: .Moments.photos(count: files.count - videos))) }
        if videos > 0 { parts.append(String(localized: .Moments.videos(count: videos))) }
        if likes > 0 { parts.append(String(localized: .Moments.likes(count: likes))) }
        if liked { parts.append(String(localized: .Moments.liked)) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: - The feed

/// What the feed shows when it has no moments.
struct EmptyFeed: View {
    let feed: MomentsFeed

    var body: some View {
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
struct MoreMoments: View {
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

// MARK: - A moment

/// Says why a like was not sent.
struct LikeProblemLabel: View {
    let problem: SyncProblem

    var body: some View {
        Label { Text(plain: problem.likeText) } icon: {
            Image(systemName: problem == .noConnection ? "wifi.slash" : "exclamationmark.triangle")
        }
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension SyncProblem {
    /// Why a like was not sent.
    var likeText: LocalizedStringResource {
        switch self {
        case .noConnection: .Moments.likeOffline
        case .sessionExpired: .Moments.likeExpired
        case .server(let message): .Moments.likeServer(message: message)
        case .unexpectedAnswer, .storage: .Moments.likeFailed
        }
    }
}

/// Keeps the place of a photo or video free until it is loaded, so that nothing moves.
struct MediaFrame<Content: View>: View {
    let file: MomentFile
    /// The width and the height of the picture, when they are known better.
    var ratio: Double?
    @ViewBuilder let content: Content

    var body: some View {
        Color.clear
            .aspectRatio(ratio ?? file.aspectRatio ?? 4.0 / 3, contentMode: .fit)
            .overlay { content }
            .clipShape(.rect(cornerRadius: 8))
            .frame(maxHeight: 640, alignment: .leading)
    }
}

/// The small picture of a photo or video.
struct SmallPicture: View {
    let file: MomentFile

    var body: some View {
        FilePicture(file: file.thumbnail) { image, _ in
            image.resizable().scaledToFill()
        } placeholder: { _ in
            Rectangle().fill(.quaternary)
        }
    }
}

struct NeedsConnection: View {
    var body: some View {
        Label(.Moments.needsConnection, systemImage: "wifi.slash")
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
