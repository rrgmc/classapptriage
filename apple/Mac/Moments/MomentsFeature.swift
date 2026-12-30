import ClassApp
import Observation
import SwiftUI
import TriageKit

enum MomentsFeature {
    /// Whether the sidebar and the Mailbox menu offer the moments.
    static let isAvailable = true
}

/// What the main window shows of the moments.
@Observable
final class MomentsModel {
    enum VideoPhase: Equatable {
        case loading
        case playing(URL)
        case failed
    }

    /// The selected moment. It is open in the reading pane.
    var selection: Int? {
        didSet {
            guard selection != oldValue else { return }
            preview.close()
            stopVideo()
        }
    }

    /// The video that was started last. Only one plays at a time.
    private(set) var video: (file: RemoteFile, phase: VideoPhase)?

    @ObservationIgnored private let files: FileCache
    @ObservationIgnored private let preview: FilePreview
    @ObservationIgnored private var task: Task<Void, Never>?

    init(files: FileCache, preview: FilePreview) {
        self.files = files
        self.preview = preview
    }

    /// Plays a video, which is loaded first when needed. It then also plays without a connection.
    func play(_ file: RemoteFile) {
        stopVideo()
        video = (file, .loading)
        task = Task { [files] in
            let url = try? await files.url(of: file)
            if Task.isCancelled { return }
            video = (file, url.map(VideoPhase.playing) ?? .failed)
        }
    }

    func stopVideo() {
        task?.cancel()
        task = nil
        video = nil
    }
}

extension MainWindowModel {
    /// The moments of the selected mailbox, or nil when it holds messages.
    var momentsFeed: MomentsFeed? {
        guard let mailbox, mailbox.kind == .moments else { return nil }
        return services.moments.feed(inboxID: mailbox.inboxID)
    }

    /// The moment in the reading pane.
    var openMoment: Moment? { moments.selection.flatMap { momentsFeed?.moment($0) } }

    /// The photos and videos of the moment in the reading pane.
    var openMomentFiles: [MomentFile] {
        guard let inboxID = mailbox?.inboxID else { return [] }
        return openMoment?.files(inboxID: inboxID) ?? []
    }

    /// The photo or video that commands act on: the selected one, or the first one.
    var targetMomentFile: MomentFile? {
        let files = openMomentFiles
        return files.first { $0.file == preview.selected } ?? files.first
    }
}

/// The items for the open moment, in the Message menu.
struct MomentsMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        let moment = window?.openMoment
        Button(moment?.liked == true ? .Moments.unlike : .Moments.like) {
            if let moment { window?.momentsFeed?.toggleLike(moment.id) }
        }
        .keyboardShortcut("l")
        .disabled(moment.map { window?.momentsFeed?.liking.contains($0.id) == true } ?? true)
        let file = window?.targetMomentFile
        Button(.Moments.playVideo) { if let file { window?.moments.play(file.file) } }
            .disabled(file?.isVideo != true)
        Divider()
    }
}
