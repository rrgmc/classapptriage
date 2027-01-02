import AVFAudio
import Foundation
import Observation
import TriageKit
import UniformTypeIdentifiers

/// Opens attachments and pictures in Quick Look. It fills the screen, enlarges photos, and plays sound and video.
@Observable
final class FilePreview {
    /// The files that Quick Look can show one after the other.
    var available: [RemoteFile] = []
    /// The file that Quick Look shows. Nil closes it.
    var shown: URL?
    private(set) var urls: [URL] = []
    /// The file that is being loaded.
    private(set) var loading: RemoteFile?
    /// The file that could not be loaded.
    private(set) var failed: RemoteFile?

    @ObservationIgnored private let files: FileCache
    @ObservationIgnored private var task: Task<Void, Never>?

    init(files: FileCache) { self.files = files }

    /// Shows a file, which is loaded first when it is not on this device yet.
    func open(_ file: RemoteFile) {
        task?.cancel()
        loading = nil
        failed = nil
        if let url = files.cachedURL(of: file) { return show(url) }
        loading = file
        task = Task { [files] in
            let url = try? await files.url(of: file)
            if Task.isCancelled { return }
            loading = nil
            if let url { show(url) } else { failed = file }
        }
    }

    /// Waits until the file is shown or could not be loaded.
    func waitUntilDone() async { await task?.value }

    func close() {
        task?.cancel()
        task = nil
        loading = nil
        failed = nil
        available = []
        shown = nil
    }

    func isStored(_ file: RemoteFile) -> Bool { files.cachedURL(of: file) != nil }

    private func show(_ url: URL) {
        urls = available.compactMap(files.cachedURL)
        if !urls.contains(url) { urls = [url] }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .audiovisualContent) == true {
            // The person asked for the sound, so it also plays when the iPhone is silent.
            try? AVAudioSession.sharedInstance().setCategory(.playback)
        }
        shown = url
    }
}
