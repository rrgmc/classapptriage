import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The files that were handed to other apps.
///
/// They are copies in a temporary folder. The other app may still read them after the person has shared
/// them, so they stay until the next start of the app, or until logout.
public actor SharedFiles {
    private let folder: URL
    private let cache: FileCache
    /// Grows when everything is deleted, so that work from before adds nothing.
    private var generation = 0

    init(folder: URL, cache: FileCache) {
        self.folder = folder
        self.cache = cache
    }

    /// Writes files, each with a safe name that is only used once among them.
    public func write(_ files: [(name: String, data: Data)]) throws -> [URL] {
        let folder = try newFolder()
        var taken: Set<String> = []
        return try files.map { file in
            let url = folder.appending(path: SafeFileName.unique(file.name, taken: &taken))
            try file.data.write(to: url)
            return url
        }
    }

    /// Copies files of the server, which are loaded first when needed. Either all of them arrive or none.
    public func copy(_ files: [RemoteFile]) async throws -> [URL] {
        let started = generation
        var loaded: [URL] = []
        for file in files { loaded.append(try await cache.url(of: file)) }
        guard started == generation else { throw FileCacheError.notLoaded }

        let folder = try newFolder()
        var taken: Set<String> = []
        return try zip(files, loaded).map { file, source in
            // The server resizes images, which can change their type but not their name.
            let type = Self.imageType(of: source)
            let isOther = type.map { UTType(filenameExtension: source.pathExtension)?.conforms(to: $0) != true } ?? false
            let name = SafeFileName.file(
                file.name, fallback: "ClassApp", ending: type?.preferredFilenameExtension, replacesEnding: isOther)
            let url = folder.appending(path: SafeFileName.unique(name, taken: &taken))
            try FileManager.default.copyItem(at: source, to: url)
            return url
        }
    }

    /// Deletes every shared file, at the start of the app and on logout.
    public func removeAll() {
        generation += 1
        try? FileManager.default.removeItem(at: folder)
    }

    private func newFolder() throws -> URL {
        let new = folder.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
        return new
    }

    private static func imageType(of file: URL) -> UTType? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let type = CGImageSourceGetType(source)
        else { return nil }
        // A PDF is also an image source.
        return UTType(type as String).flatMap { $0.conforms(to: .image) ? $0 : nil }
    }
}
