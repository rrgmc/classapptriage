import TriageKit
import UIKit

/// The time that iOS gives an app after the person left it. Tests replace it.
protocol BackgroundTime: AnyObject {
    /// Asks for it. `isOver` runs just before iOS stops the app.
    func begin(isOver: @escaping @MainActor () -> Void)
    /// Gives the rest back. Without it, iOS ends the app instead of only stopping it.
    func end()
}

final class SystemBackgroundTime: BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    func begin(isOver: @escaping @MainActor () -> Void) {
        end()
        id = UIApplication.shared.beginBackgroundTask(withName: "send-changes", expirationHandler: isOver)
    }

    func end() {
        if id == .invalid { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Sends the last changes when the person leaves the app, such as a deletion that is still held.
///
/// iOS gives the app about 30 seconds for that, and no promise. What is not sent by then stays in the queue, and goes
/// out at the next start or sync.
final class SendAfterLeaving {
    private let services: TriageServices
    private let actions: ActionsModel
    private let time: any BackgroundTime
    private var task: Task<Void, Never>?

    init(services: TriageServices, actions: ActionsModel, time: any BackgroundTime = SystemBackgroundTime()) {
        self.services = services
        self.actions = actions
        self.time = time
    }

    func personLeft() {
        stop()
        // At once: later, iOS may already have stopped the app.
        time.begin { [weak self] in self?.stop() }
        task = Task { [weak self, services, actions] in
            // The last command may still be on its way into the queue.
            await actions.waitUntilDone()
            await services.changes.sendWaitingChanges()
            if !Task.isCancelled { self?.stop() }
        }
    }

    /// The changes are sent as usual again, and Undo works for the rest of the hold.
    func personCameBack() { stop() }

    func stop() {
        task?.cancel()
        task = nil
        time.end()
    }
}
