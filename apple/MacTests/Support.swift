import Foundation
import InventedClassApp
import TriageKit

@testable import ClassAppTriageMac

/// An app of its own, with an invented server and an empty folder.
@MainActor
struct TestApp {
    let server: InventedServer
    let environment: TriageEnvironment
    let model: AppModel
    /// Changes are only sent when a test moves this clock, or syncs.
    let clock = InventedClock()
    private let folder = URL.temporaryDirectory.appending(path: "tests-\(UUID().uuidString)")

    init(_ behavior: InventedServer.Behavior = .init(), signedIn: Bool = true) {
        server = InventedServer(behavior: behavior)
        environment = server.environment(
            folder: folder, defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
            tokenStore: MemoryTokenStore(signedIn ? InventedServer.signedIn : nil), clock: clock)
        model = AppModel(environment: environment)
    }

    /// Starts and waits for the first sync.
    func start() async {
        await model.services.start()
        await model.services.sync.waitUntilDone()
        await model.services.library.reload()
        model.window.followLibrary()
    }

    func remove() {
        UserDefaults.standard.removePersistentDomain(forName: folder.lastPathComponent)
        try? FileManager.default.removeItem(at: folder)
    }
}

func key(_ messageID: Int, inbox: Int = InventedContent.inboxIDs[0]) -> MessageKey {
    MessageKey(inboxID: inbox, messageID: messageID)
}
