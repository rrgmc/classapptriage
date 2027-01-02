import ClassApp
import ClassAppTriage
import Foundation
import TriageKit
import os

/// A ClassApp server in memory, with invented messages, polls and moments. It answers the requests of
/// the real client, and never connects to anything.
///
/// The demo of the app and the tests use it. In a debug build every login and password is accepted, except
/// for these:
/// - The password "wrong" is rejected.
/// - A login that starts with "code" also needs a one-time code. Every code but "wrong" is accepted.
/// - A login that starts with "other" is another account.
public final class InventedServer: Sendable {
    /// How the server behaves. Only debug builds can make it do something wrong.
    public struct Behavior: Equatable, Sendable {
        /// Each answer takes this long.
        public var delay = Duration.milliseconds(150)

        #if DEBUG
            /// Nothing can be reached.
            public var isOffline = false
            /// The session is rejected. A new login ends this.
            public var isSessionExpired = false
            /// Changes, votes and likes are rejected.
            public var rejectsChanges = false
            /// A request that changes one of these messages is rejected as a whole.
            public var rejectedMessages: Set<Int> = []
            /// Requests that change messages get an answer that does not come from ClassApp.
            public var hasFaultyChanges = false
            /// Nothing can be reached after this many more requests that change messages. The device still
            /// believes that it has a connection.
            public var changesUntilOffline: Int?
            /// The GraphQL operations that never arrive, as if the connection were lost just then.
            public var unreachableOperations: Set<String> = []
            /// The GraphQL operations that the server does, but whose answer is lost.
            public var lostAnswers: Set<String> = []
            /// After this many more requests, each one waits before it reaches the server, until this changes.
            public var requestsUntilStall: Int?
        #else
            let isOffline = false
            let isSessionExpired = false
            let rejectsChanges = false
            let rejectedMessages: Set<Int> = []
            let hasFaultyChanges = false
            let unreachableOperations: Set<String> = []
            let lostAnswers: Set<String> = []
        #endif

        public init() {}
    }

    /// A request that changed the state of messages.
    public struct ReceivedChange: Equatable, Sendable {
        public var inboxID: Int
        public var messageIDs: [Int]
        /// READ, AS_UNREAD or DELETED.
        public var status: String

        public init(inboxID: Int, messageIDs: [Int], status: String) {
            self.inboxID = inboxID
            self.messageIDs = messageIDs
            self.status = status
        }
    }

    struct State {
        var behavior = Behavior()
        var content: InventedContent
        var operations: [String] = []
        var openedMessages: [Int] = []
        var receivedChanges: [ReceivedChange] = []
        var waitingRequests = 0
        var stalledRequests = 0
        var openedFiles: [String] = []
        var connectionListeners: [UUID: AsyncStream<Bool>.Continuation] = [:]
    }

    let state: OSAllocatedUnfairLock<State>
    private let host: String

    public init(content: InventedContent = InventedContent(), behavior: Behavior = Behavior()) {
        state = OSAllocatedUnfairLock(initialState: State(behavior: behavior, content: content))
        host = "server-\(UUID().uuidString.lowercased()).invented.example"
        state.withLock { $0.content.filesAddress = "https://\(host)/files/" }
        InventedProtocol.servers.withLock { [host] in $0[host] = self }
    }

    public var behavior: Behavior {
        get { state.withLock { $0.behavior } }
        set {
            let listeners = state.withLock { state in
                let changed = state.behavior.isOffline != newValue.isOffline
                state.behavior = newValue
                return changed ? Array(state.connectionListeners.values) : []
            }
            for listener in listeners { listener.yield(!newValue.isOffline) }
        }
    }

    /// The names of the operations that arrived, in their order.
    public var operations: [String] { state.withLock { $0.operations } }
    /// The ids of the messages whose contents were asked for.
    public var openedMessages: [Int] { state.withLock { $0.openedMessages } }
    /// The changes of messages that the server accepted, in their order.
    public var receivedChanges: [ReceivedChange] { state.withLock { $0.receivedChanges } }
    /// How many requests arrived and have no answer yet.
    public var waitingRequests: Int { state.withLock { $0.waitingRequests } }
    /// The names of the files that were asked for.
    public var openedFiles: [String] { state.withLock { $0.openedFiles } }

    /// Changes what is on the server, as if somebody else had done it.
    public func update(_ change: @Sendable (inout InventedContent) -> Void) {
        state.withLock { change(&$0.content) }
    }

    public func content<Value: Sendable>(_ read: @Sendable (InventedContent) -> Value) -> Value {
        state.withLock { read($0.content) }
    }

    #if DEBUG
        /// How many requests wait because of ``Behavior/requestsUntilStall``.
        public var stalledRequests: Int { state.withLock { $0.stalledRequests } }

        fileprivate func stallIfWanted() async {
            let isStalled = state.withLock { state in
                guard let left = state.behavior.requestsUntilStall else { return false }
                if left > 0 { state.behavior.requestsUntilStall = left - 1 } else { state.stalledRequests += 1 }
                return left == 0
            }
            guard isStalled else { return }
            while behavior.requestsUntilStall == 0, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(2)) }
            state.withLock { $0.stalledRequests -= 1 }
        }
    #endif

    // MARK: - Connecting the app

    public var clientConfiguration: ClassAppClient.Configuration {
        var configuration = ClassAppClient.Configuration()
        configuration.endpoint = URL(string: "https://\(host)/graphql")!
        return configuration
    }

    /// A session that only reaches invented servers.
    public static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [InventedProtocol.self]
        return URLSession(configuration: configuration)
    }()

    /// A session for a person who is already signed in.
    public static let signedIn = StoredSession(
        accessToken: "invented-token", userID: InventedContent.userID, login: InventedSource.shared.user.email)

    /// The rules of the demo, which also know the words of the school in English.
    public static var demoRules: TriageConfig { InventedSource.shared.rules }

    /// The inbox whose messages are in this language, or the first one.
    public static func inboxID(language: String) -> Int {
        let inboxes = InventedSource.shared.inboxes
        return (inboxes.first { $0.language == language } ?? inboxes[0]).id
    }

    /// Everything that the app needs to use this server. Nothing is written outside `folder`, `defaults`
    /// and `tokenStore`.
    public func environment(
        folder: URL, defaults: UserDefaults, tokenStore: any TokenStore, clock: any AppClock = SystemClock()
    ) -> TriageEnvironment {
        var environment = TriageEnvironment(
            folder: folder, defaults: defaults, tokenStore: tokenStore, clientConfiguration: clientConfiguration,
            session: Self.session, fileSession: Self.session, connection: InventedConnection(server: self),
            clock: clock)
        environment.sharedFilesFolder = folder.appending(path: "Shared")
        return environment
    }
}

/// Follows ``InventedServer/Behavior/isOffline``.
struct InventedConnection: ConnectionMonitor {
    let server: InventedServer

    func states() -> AsyncStream<Bool> {
        let (stream, continuation) = AsyncStream.makeStream(of: Bool.self)
        let id = UUID()
        let isOffline = server.state.withLock { state in
            state.connectionListeners[id] = continuation
            return state.behavior.isOffline
        }
        continuation.yield(!isOffline)
        continuation.onTermination = { [weak server] _ in
            server?.state.withLock { _ = $0.connectionListeners.removeValue(forKey: id) }
        }
        return stream
    }
}

/// Hands the requests of a session to the server that their host names.
final class InventedProtocol: URLProtocol, @unchecked Sendable {
    static let servers = OSAllocatedUnfairLock(initialState: [String: InventedServer]())

    private let answer = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let server = Self.servers.withLock({ $0[url.host() ?? ""] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        let body = request.bodyData
        let isAuthorized = request.value(forHTTPHeaderField: "Authorization") != nil
        let task = Task {
            let behavior = server.behavior
            if behavior.isOffline {
                self.client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }
            server.state.withLock { $0.waitingRequests += 1 }
            defer { server.state.withLock { $0.waitingRequests -= 1 } }
            try? await Task.sleep(for: behavior.delay)
            if Task.isCancelled { return }
            let operation = url.path() == "/graphql" ? InventedServer.operationName(of: body) : ""
            #if DEBUG
                await server.stallIfWanted()
                if Task.isCancelled { return }
            #endif
            if behavior.unreachableOperations.contains(operation) {
                self.client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
                return
            }
            if operation.isEmpty { server.state.withLock { $0.openedFiles.append(url.lastPathComponent) } }
            let (status, data) =
                url.path() == "/graphql"
                ? server.answer(body, isAuthorized: isAuthorized)
                : InventedFiles.data(for: url.lastPathComponent).map { (200, $0) } ?? (404, Data())
            if Task.isCancelled { return }
            if behavior.lostAnswers.contains(operation) {
                self.client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
                return
            }
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: data)
            self.client?.urlProtocolDidFinishLoading(self)
        }
        answer.withLock { $0 = task }
    }

    override func stopLoading() { answer.withLock { $0?.cancel() } }
}

extension URLRequest {
    /// The body, which a session hands to a protocol as a stream.
    fileprivate var bodyData: Data {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data += buffer[..<count] }
        return data
    }
}
