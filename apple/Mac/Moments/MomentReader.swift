import AVKit
import ClassApp
import SwiftUI
import TriageKit

/// The right column for the selected moment: its caption, and all its photos and videos.
struct MomentReader: View {
    let window: MainWindowModel

    var body: some View {
        if let moment = window.openMoment, let feed = window.momentsFeed {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MomentHeader(moment: moment, feed: feed, window: window)
                    let caption = MessageBody(parsing: moment.content ?? "")
                    ForEach(Array(caption.parts.enumerated()), id: \.offset) { _, part in
                        if case .text(let text) = part { BodyText(text: text) }
                    }
                    ForEach(window.openMomentFiles) { file in
                        if file.isVideo { MomentVideo(window: window, file: file) } else {
                            MomentPhoto(window: window, file: file)
                        }
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: window.openMomentFiles.map(\.file), initial: true) { _, files in
                window.preview.available = files
            }
            // A new moment starts at its top.
            .id(moment.id)
        } else {
            ContentUnavailableView(.Moments.noSelection, systemImage: "photo.on.rectangle")
        }
    }
}

private struct MomentHeader: View {
    let moment: Moment
    let feed: MomentsFeed
    let window: MainWindowModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                PersonPicture(
                    name: moment.entity?.fullname ?? "",
                    picture: moment.entity?.picture?.uri.flatMap(URL.init(string:)).map {
                        RemoteFile(url: $0, name: "picture", owner: .people)
                    })
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: moment.entity?.fullname ?? "")
                        .fontWeight(.medium)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                    if let date = moment.created {
                        Text(date, format: .dateTime.day().month(.abbreviated).year().hour().minute())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 12)
                if moment.likes > 0 {
                    Text(.Moments.likes(count: moment.likes))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                likeButton
            }
            if let problem = feed.likeProblem, problem.momentID == moment.id {
                Label { Text(plain: text(for: problem.problem)) } icon: {
                    Image(systemName: problem.problem == .noConnection ? "wifi.slash" : "exclamationmark.triangle")
                }
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var likeButton: some View {
        Button { feed.toggleLike(moment.id) } label: {
            Label {
                Text(moment.liked ? .Moments.unlike : .Moments.like)
            } icon: {
                Image(systemName: moment.liked ? "heart.fill" : "heart")
                    .foregroundStyle(moment.liked ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            }
        }
        .disabled(feed.liking.contains(moment.id))
    }

    private func text(for problem: SyncProblem) -> LocalizedStringResource {
        switch problem {
        case .noConnection: .Moments.likeOffline
        case .sessionExpired: .Moments.likeExpired
        case .server(let message): .Moments.likeServer(message: message)
        case .unexpectedAnswer, .storage: .Moments.likeFailed
        }
    }
}

/// Keeps the place of a photo or video free until it is loaded, so that nothing moves.
private struct MediaFrame<Content: View>: View {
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

private struct SmallPicture: View {
    let file: MomentFile

    var body: some View {
        FilePicture(file: file.thumbnail) { image, _ in
            image.resizable().scaledToFill()
        } placeholder: { _ in
            Rectangle().fill(.quaternary)
        }
    }
}

/// A photo in full size. Until it is there, its small picture is shown.
private struct MomentPhoto: View {
    let window: MainWindowModel
    let file: MomentFile

    var body: some View {
        FilePicture(file: file.file) { image, size in
            MediaFrame(file: file, ratio: size.width / size.height) {
                PreviewableFile(file: file.file, preview: window.preview) {
                    image.resizable()
                        .scaledToFit()
                        .accessibilityLabel(Text(.Moments.photo))
                }
            }
        } placeholder: { state in
            VStack(alignment: .leading, spacing: 6) {
                MediaFrame(file: file) {
                    SmallPicture(file: file)
                        .overlay { if state == .loading { ProgressView() } }
                }
                if state == .failed { NeedsConnection() }
            }
        }
    }
}

/// A video that plays in its place.
private struct MomentVideo: View {
    let window: MainWindowModel
    let file: MomentFile

    private var phase: MomentsModel.VideoPhase? {
        window.moments.video.flatMap { $0.file == file.file ? $0.phase : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MediaFrame(file: file) {
                if case .playing(let url) = phase { VideoPlayerView(url: url) } else {
                    PreviewableFile(file: file.file, preview: window.preview) {
                        SmallPicture(file: file)
                            .accessibilityLabel(Text(.Moments.video))
                    }
                    .overlay { playButton }
                }
            }
            if phase == .failed || window.preview.failed == file.file { NeedsConnection() }
        }
    }

    @ViewBuilder private var playButton: some View {
        if phase == .loading || window.preview.loading == file.file {
            ProgressView()
                .controlSize(.large)
        } else {
            Button { window.moments.play(file.file) } label: {
                Image(systemName: "play.fill")
                    .font(.title)
                    .padding(10)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .help(Text(.Moments.playVideo))
            .accessibilityLabel(Text(.Moments.playVideo))
        }
    }
}

private struct NeedsConnection: View {
    var body: some View {
        Label(.Moments.needsConnection, systemImage: "wifi.slash")
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The system's player, with its controls, keys and full screen.
private struct VideoPlayerView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.showsFullScreenToggleButton = true
        view.player = AVPlayer(url: url)
        view.player?.play()
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {}

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}
