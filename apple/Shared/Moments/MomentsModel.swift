import Foundation
import Observation
import TriageKit

/// The moment that is open, and its video.
@Observable
final class MomentsModel {
    enum VideoPhase: Equatable {
        case loading
        case playing(URL)
        case failed
    }

    /// The selected moment. It is open.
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
    /// Opens the photos and videos in Quick Look.
    @ObservationIgnored let preview: FilePreview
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
