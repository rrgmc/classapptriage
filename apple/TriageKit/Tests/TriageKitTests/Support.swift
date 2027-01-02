import ClassApp
import Foundation
import InventedClassApp

@testable import TriageKit

/// A folder and user defaults of one test. Both are deleted with it.
final class Workspace {
    let folder = FileManager.default.temporaryDirectory.appending(path: "TriageKitTests-\(UUID().uuidString)")
    let defaults: UserDefaults
    private let suite = "TriageKitTests-\(UUID().uuidString)"

    init() { defaults = UserDefaults(suiteName: suite)! }

    deinit {
        try? FileManager.default.removeItem(at: folder)
        defaults.removePersistentDomain(forName: suite)
    }

    /// The services of an app that talks to `server`. Calling it again is like starting the app again.
    @MainActor
    func services(
        _ server: InventedServer, tokenStore: any TokenStore, clock: any AppClock = SystemClock()
    ) -> TriageServices {
        TriageServices(
            server.environment(folder: folder, defaults: defaults, tokenStore: tokenStore, clock: clock))
    }
}

extension InventedServer {
    /// A server that answers at once.
    static func quick(content: InventedContent = InventedContent()) -> InventedServer {
        var behavior = Behavior()
        behavior.delay = .zero
        return InventedServer(content: content, behavior: behavior)
    }
}

extension TriageServices {
    /// Starts the app and waits for the first sync.
    func startAndSync() async {
        await start()
        await sync.waitUntilDone()
        await library.reload()
    }

    func syncNow() async {
        sync.sync()
        await sync.waitUntilDone()
        await library.reload()
    }
}

let firstInbox = InventedContent.inboxIDs[0]
let secondInbox = InventedContent.inboxIDs[1]

func key(_ id: Int, _ inbox: Int = firstInbox) -> MessageKey { MessageKey(inboxID: inbox, messageID: id) }

func message(_ id: Int, sender: Int = 7, sent: Date? = nil) -> Message {
    Message(id: id, summary: "Message \(id)", sentAt: sent, entity: Entity(id: sender, fullname: "Sender"))
}

func change(_ id: Int, _ kind: ChangeKind, of message: Int, inbox: Int = firstInbox, isSent: Bool = false)
    -> PendingChange
{
    PendingChange(
        id: id, message: key(message, inbox), kind: kind, created: .now, sendAfter: .now, isSent: isSent)
}

struct TookTooLong: Error {}

/// Lets the app work until `condition` is true. It gives up after a minute: in CI, a sync can take more
/// than 10 seconds while many tests run at once.
@MainActor
func until(_ condition: () async throws -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(60)
    while try await !condition() {
        if ContinuousClock.now > end { throw TookTooLong() }
        await Task.yield()
    }
}
