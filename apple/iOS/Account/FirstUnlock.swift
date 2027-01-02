import TriageKit

/// Until the first unlock after a restart of the iPhone, an app can read neither its files nor its session. It would look
/// signed out, and have no rules of its own.
enum FirstUnlock {
    /// Waits until the session can be read, and returns whether that was needed.
    static func wait(for tokenStore: any TokenStore, pause: Duration = .seconds(1)) async -> Bool {
        var hadToWait = false
        while await needsUnlock(tokenStore) {
            hadToWait = true
            // The time does not run while iOS has stopped the app.
            try? await Task.sleep(for: pause)
        }
        return hadToWait
    }

    private static func needsUnlock(_ tokenStore: any TokenStore) async -> Bool {
        await Task.detached {
            do {
                _ = try tokenStore.load()
                return false
            } catch {
                return (error as? KeychainError)?.needsUnlock == true
            }
        }.value
    }
}
