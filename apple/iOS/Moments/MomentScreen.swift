import AVFAudio
import AVKit
import ClassApp
import SwiftUI
import TriageKit

/// The open moment: its caption, and all its photos and videos. A tap shows a photo on the whole screen.
struct MomentScreen: View {
    let screen: MainScreenModel

    var body: some View {
        if let moment = screen.openMoment, let feed = screen.momentsFeed {
            let files = moment.files(inboxID: feed.inboxID)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MomentAuthor(moment: moment) {
                        if let date = moment.created {
                            Text(date, format: .dateTime.day().month(.abbreviated).year().hour().minute())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    let caption = MessageBody(parsing: moment.content ?? "")
                    ForEach(Array(caption.parts.enumerated()), id: \.offset) { _, part in
                        if case .text(let text) = part { BodyText(text: text) }
                    }
                    MomentLikes(moment: moment, feed: feed)
                    ForEach(files) { file in
                        Group {
                            if file.isVideo { MomentVideo(moments: screen.moments, file: file) } else {
                                MomentPhoto(preview: screen.moments.preview, file: file)
                            }
                        }
                        .contextMenu {
                            Button(
                                file.isVideo ? .Sharing.thisVideo : .Sharing.thisPhoto, systemImage: "square.and.arrow.up"
                            ) { screen.sharing.share([file.file], of: moment) }
                        }
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: files.map(\.file), initial: true) { _, files in screen.moments.preview.available = files }
            // A new moment starts at its top.
            .id(moment.id)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareMenu(sharing: screen.sharing, isReady: !files.isEmpty) {
                        MomentSharingItems(sharing: screen.sharing, moment: moment, inboxID: feed.inboxID)
                    }
                }
            }
        } else {
            ContentUnavailableView(.Moments.noSelection, systemImage: MailboxKind.moments.systemImage)
        }
    }
}

/// A photo in full size. Until it is there, its small picture is shown.
private struct MomentPhoto: View {
    let preview: FilePreview
    let file: MomentFile

    var body: some View {
        FilePicture(file: file.file) { image, size in
            Button { preview.open(file.file) } label: {
                MediaFrame(file: file, ratio: size.width / size.height) { image.resizable().scaledToFit() }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(.Moments.photo))
            .accessibilityAddTraits(.isImage)
        } placeholder: { state in
            VStack(alignment: .leading, spacing: 6) {
                MediaFrame(file: file) {
                    SmallPicture(file: file)
                        .overlay { if state == .loading { ProgressView() } }
                }
                .accessibilityElement()
                .accessibilityLabel(Text(.Moments.photo))
                .accessibilityAddTraits(.isImage)
                if state == .failed { NeedsConnection() }
            }
        }
    }
}

/// A video that plays in its place. The system's player can fill the screen.
private struct MomentVideo: View {
    let moments: MomentsModel
    let file: MomentFile

    private var phase: MomentsModel.VideoPhase? {
        moments.video.flatMap { $0.file == file.file ? $0.phase : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MediaFrame(file: file) {
                if case .playing(let url) = phase { VideoPlayerView(url: url) } else {
                    SmallPicture(file: file)
                        .accessibilityHidden(true)
                        .overlay { playButton }
                }
            }
            if phase == .failed { NeedsConnection() }
        }
    }

    @ViewBuilder private var playButton: some View {
        if phase == .loading {
            ProgressView().controlSize(.large)
        } else {
            Button { moments.play(file.file) } label: {
                Image(systemName: "play.fill").font(.title).padding(10)
            }
            .modifier(ButtonOnPicture())
            .buttonBorderShape(.circle)
            .accessibilityLabel(Text(.Moments.playVideo))
        }
    }
}

private struct VideoPlayerView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        // The person asked for the video, so its sound also plays when the iPhone is silent.
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let controller = AVPlayerViewController()
        controller.player = AVPlayer(url: url)
        controller.player?.play()
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) {
        controller.player?.pause()
        controller.player = nil
    }
}
