import AppKit
import Observation
import SwiftUI
import TriageKit
import UniformTypeIdentifiers

/// Opens attachments and pictures: with Quick Look, in their app, or as a copy.
@Observable
final class FilePreview {
    /// The files that Quick Look can show one after the other.
    var available: [RemoteFile] = []
    /// The file that commands act on.
    var selected: RemoteFile?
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

    /// The selected file, or the first one.
    var target: RemoteFile? { selected ?? available.first }

    func close() {
        task?.cancel()
        task = nil
        loading = nil
        failed = nil
        selected = nil
        available = []
        shown = nil
    }

    /// Opens Quick Look, or closes it.
    func toggle(_ file: RemoteFile) {
        if shown != nil {
            shown = nil
        } else {
            selected = file
            withURL(of: file) { preview, url in
                preview.urls = preview.available.compactMap(preview.files.cachedURL)
                if !preview.urls.contains(url) { preview.urls = [url] }
                preview.shown = url
            }
        }
    }

    func open(_ file: RemoteFile) {
        withURL(of: file) { _, url in NSWorkspace.shared.open(url) }
    }

    /// Asks for a place and saves a copy there.
    func save(_ file: RemoteFile) {
        withURL(of: file) { _, url in
            let panel = NSSavePanel()
            panel.nameFieldStringValue = url.lastPathComponent
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let destination = panel.url else { return }
            do {
                // The panel already asked whether to replace a file.
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: url, to: destination)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    /// Loads the file when it is not on this device yet.
    private func withURL(of file: RemoteFile, _ action: @escaping (FilePreview, URL) -> Void) {
        failed = nil
        if let url = files.cachedURL(of: file) { return action(self, url) }
        task?.cancel()
        loading = file
        task = Task { [files] in
            let url = try? await files.url(of: file)
            if Task.isCancelled { return }
            loading = nil
            if let url { action(self, url) } else { failed = file }
        }
    }

    /// What a drag to the Finder or to another app carries. A file that is not on this device is loaded
    /// when it is dropped.
    func itemProvider(for file: RemoteFile) -> NSItemProvider {
        if let url = files.cachedURL(of: file), let provider = NSItemProvider(contentsOf: url) { return provider }
        let provider = NSItemProvider()
        let name = file.name as NSString
        provider.suggestedName = name.deletingPathExtension
        provider.registerFileRepresentation(
            for: UTType(filenameExtension: name.pathExtension) ?? .data, visibility: .all
        ) { @Sendable [files] completion in
            let completion = UncheckedCompletion(call: completion)
            Task {
                do {
                    completion.call(try await files.url(of: file), false, nil)
                } catch {
                    completion.call(nil, false, error)
                }
            }
            return nil
        }
        return provider
    }
}

/// The provider's completion handler may be called on any thread.
private nonisolated struct UncheckedCompletion: @unchecked Sendable {
    let call: (URL?, Bool, (any Error)?) -> Void
}

/// Makes a view stand for a file: it can be selected, dragged, and opened with Quick Look.
struct PreviewableFile<Content: View>: View {
    let file: RemoteFile
    let preview: FilePreview
    /// A click opens this address instead of selecting the file.
    var link: URL?
    @ViewBuilder let content: Content

    @Environment(\.openURL) private var openURL
    @FocusState private var isFocused: Bool

    var body: some View {
        content
            .contentShape(.rect)
            .focusable()
            .focused($isFocused)
            .onChange(of: isFocused) { _, focused in if focused { preview.selected = file } }
            .onTapGesture(count: 2) { preview.open(file) }
            .onTapGesture {
                isFocused = true
                if let link { openURL(link) }
            }
            .onKeyPress(.space) {
                preview.toggle(file)
                return .handled
            }
            .onKeyPress(.return) {
                if let link { openURL(link) } else { preview.open(file) }
                return .handled
            }
            .onDrag { preview.itemProvider(for: file) }
            .contextMenu { FileMenuItems(file: file, preview: preview, link: link) }
            .help(link?.absoluteString ?? file.name)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(link == nil ? .isButton : .isLink)
            .accessibilityAction { if let link { openURL(link) } else { preview.toggle(file) } }
    }
}

struct FileMenuItems: View {
    let file: RemoteFile
    let preview: FilePreview
    var link: URL?
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let link {
            Button(.Reader.openLink) { openURL(link) }
            Divider()
        }
        Button(.Reader.quickLook) { preview.toggle(file) }
        Button(.Reader.openFile) { preview.open(file) }
        Button(.Reader.saveAs) { preview.save(file) }
    }
}
