import ClassApp
import CryptoKit
import Foundation

/// Whom a file belongs to. The files of an owner are deleted together with it.
public struct FileOwner: Hashable, Sendable {
    let path: String

    /// `path` names a folder of its own, such as "moments/1/2".
    public init(path: String) { self.path = path }

    /// The pictures of the senders.
    public static let people = FileOwner(path: "people")

    public static func message(_ key: MessageKey) -> FileOwner {
        FileOwner(path: "messages/\(key.inboxID)/\(key.messageID)")
    }

    /// Every message of an inbox.
    public static func inbox(_ id: Int) -> FileOwner { FileOwner(path: "messages/\(id)") }
}

/// A picture or an attachment on the server, or picture data inside a message.
public struct RemoteFile: Hashable, Sendable {
    /// An `https:` address, or a `data:` one.
    public var url: URL
    /// The name to show and to save it with.
    public var name: String
    public var owner: FileOwner

    public init(url: URL, name: String, owner: FileOwner) {
        self.url = url
        self.name = name
        self.owner = owner
    }

    /// The picture of a person, or nil when there is none.
    public init?(pictureOf entity: Entity) {
        guard let url = entity.picture?.uri.flatMap(URL.init(string:)) else { return nil }
        self.init(url: url, name: "picture", owner: .people)
    }

    /// The name without anything that means something in a path.
    var safeName: String {
        let unsafe = CharacterSet(charactersIn: "/\\:").union(.controlCharacters).union(.newlines)
        var name = name.components(separatedBy: unsafe).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        // Leaves room for the longest names that the file system takes, in bytes.
        while name.utf8.count > 200 {
            let ending = (name as NSString).pathExtension
            let base = String((name as NSString).deletingPathExtension.dropLast())
            if base.isEmpty { return "file" }
            name = ending.isEmpty || ending.utf8.count > 20 ? base : "\(base).\(ending)"
        }
        return name.isEmpty ? "file" : name
    }
}

public enum FileCacheError: Error, Equatable {
    /// There is no connection, or the file did not arrive.
    case notLoaded
    /// The address is not one that the app loads.
    case notAllowed
}

/// Keeps the pictures and attachments that the person opened, so that they open without a connection.
///
/// Each file has a folder of its own and keeps its name, which Quick Look and the Finder show.
public actor FileCache {
    private let folder: URL
    private let session: URLSession
    private var downloads: [URL: Task<URL, any Error>] = [:]
    /// Grows when everything is deleted, so that a download from before does not put its file back.
    private var generation = 0

    /// Requests carry no cookies and no session token.
    public static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    public init(folder: URL, session: URLSession = defaultSession) {
        self.folder = folder
        self.session = session
    }

    private nonisolated func location(of file: RemoteFile) -> URL {
        let digest = SHA256.hash(data: Data(file.url.absoluteString.utf8)).prefix(12)
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: file.owner.path).appending(path: name).appending(path: file.safeName)
    }

    /// The file on this device, or nil when it was not loaded yet.
    public nonisolated func cachedURL(of file: RemoteFile) -> URL? {
        let url = location(of: file)
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? url : nil
    }

    /// The file on this device, which is loaded first when needed. Two calls for the same file share one
    /// download. It goes on when the caller is canceled.
    public func url(of file: RemoteFile) async throws -> URL {
        if let cached = cachedURL(of: file) { return cached }
        let destination = location(of: file)
        if let running = downloads[destination] { return try await running.value }

        let started = generation
        let task = Task {
            let temporary = try await load(file.url)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard started == generation else { throw FileCacheError.notLoaded }
            try makePrivateFolder(at: folder)
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporary, to: destination)
            return destination
        }
        downloads[destination] = task
        defer { if started == generation { downloads[destination] = nil } }
        return try await task.value
    }

    /// Loads an address into a temporary file.
    private func load(_ url: URL) async throws -> URL {
        switch url.scheme?.lowercased() {
        case "https":
            let (file, response): (URL, URLResponse)
            do {
                (file, response) = try await session.download(from: url)
            } catch {
                throw FileCacheError.notLoaded
            }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                try? FileManager.default.removeItem(at: file)
                throw FileCacheError.notLoaded
            }
            return file
        case "data":
            guard let data = PictureData.decode(url) else { throw FileCacheError.notAllowed }
            let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try data.write(to: file)
            return file
        default:
            throw FileCacheError.notAllowed
        }
    }

    /// Deletes the files of an owner.
    public func removeFiles(of owner: FileOwner) {
        try? FileManager.default.removeItem(at: folder.appending(path: owner.path))
    }

    /// Deletes the files of every owner whose folder is directly in the one of `parent`, except these.
    func removeFiles(in parent: FileOwner, except kept: Set<FileOwner>) {
        let owners = (try? FileManager.default.contentsOfDirectory(
            atPath: folder.appending(path: parent.path).path(percentEncoded: false))) ?? []
        for name in owners {
            let owner = FileOwner(path: "\(parent.path)/\(name)")
            if !kept.contains(owner) { removeFiles(of: owner) }
        }
    }

    /// Deletes every file and stops the downloads.
    public func removeAll() throws {
        generation += 1
        for task in downloads.values { task.cancel() }
        downloads = [:]
        if FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: folder)
        }
    }
}

/// Reads the picture that a `data:` address holds.
enum PictureData {
    static func decode(_ url: URL) -> Data? {
        let text = url.absoluteString
        guard text.lowercased().hasPrefix("data:image/"), let comma = text.firstIndex(of: ",") else { return nil }
        let content = String(text[text.index(after: comma)...])
        if text[..<comma].lowercased().hasSuffix(";base64") {
            return Data(base64Encoded: content.removingPercentEncoding ?? content, options: .ignoreUnknownCharacters)
        }
        return content.removingPercentEncoding.map { Data($0.utf8) }
    }
}
