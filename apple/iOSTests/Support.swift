import Foundation
import InventedClassApp
import TriageKit

@testable import ClassAppTriageiOS

/// An app of its own, with an invented server and an empty folder.
@MainActor
struct TestApp {
    let server: InventedServer
    let environment: TriageEnvironment
    let model: AppModel
    /// Changes are only sent when a test moves this clock, or syncs.
    let clock = InventedClock()
    private let folder = URL.temporaryDirectory.appending(path: "tests-\(UUID().uuidString)")

    /// The server answers at once, unless `behavior` says something else.
    init(
        _ behavior: InventedServer.Behavior = .quick, signedIn: Bool = true, tokenStore: (any TokenStore)? = nil
    ) {
        server = InventedServer(behavior: behavior)
        environment = server.environment(
            folder: folder, defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
            tokenStore: tokenStore ?? MemoryTokenStore(signedIn ? InventedServer.signedIn : nil), clock: clock)
        model = AppModel(environment: environment)
    }

    /// Starts and waits for the first sync.
    func start() async {
        await model.services.start()
        await sync()
    }

    /// Waits for the running sync, and shows what it brought.
    func sync() async {
        await model.services.sync.waitUntilDone()
        await model.services.library.reload()
        model.screen.followLibrary()
    }

    func remove() {
        UserDefaults.standard.removePersistentDomain(forName: folder.lastPathComponent)
        try? FileManager.default.removeItem(at: folder)
    }
}

extension InventedServer.Behavior {
    static var quick: Self {
        var behavior = Self()
        behavior.delay = .zero
        return behavior
    }
}

struct TookTooLong: Error {}

/// Lets the app work until `condition` is true. It gives up after 10 seconds.
@MainActor
func until(_ condition: () -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(10)
    while !condition() {
        if ContinuousClock.now > end { throw TookTooLong() }
        try await Task.sleep(for: .milliseconds(10))
    }
}
