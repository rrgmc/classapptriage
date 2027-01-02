import BackgroundTasks
import UIKit

/// Whether iOS lets the app check in the background.
enum BackgroundRefresh: Hashable {
    case on
    /// The person turned Background App Refresh off, for this app or for all of them.
    case off
    /// The person cannot change it, such as with parental controls.
    case restricted
}

/// The time that iOS gives for one background check.
protocol CheckTime: AnyObject {
    /// Runs shortly before the time is over. `end` must follow at once, or iOS ends the app.
    var isOver: @MainActor () -> Void { get set }
    func end(success: Bool)
}

/// The background checks of iOS. Tests and invented data use another one, because iOS has none in a simulator.
protocol CheckScheduler: AnyObject {
    /// Says what a check does. Call it once, before the launch has finished.
    func register(_ run: @escaping @MainActor (any CheckTime) -> Void)
    /// Asks for one check, which iOS starts at any time after `date`. It takes the place of an earlier request.
    func requestCheck(after date: Date)
    func cancelRequest()
    var refresh: BackgroundRefresh { get }
}

/// `BGTaskScheduler` and not the `backgroundTask` of SwiftUI: it needs no scene, it says when the time is over, and it
/// learns whether the check went well.
final class SystemCheckScheduler: CheckScheduler {
    /// `Config/iOS-Info.plist` has the same one, also with the bundle ID of a debug build.
    private let identifier = (Bundle.main.bundleIdentifier ?? "") + ".check-messages"

    func register(_ run: @escaping @MainActor (any CheckTime) -> Void) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { @Sendable task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { run(SystemCheckTime(task)) }
        }
    }

    func requestCheck(after date: Date) {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = date
        // It fails in a simulator, and while Background App Refresh is off. The settings say the latter.
        try? BGTaskScheduler.shared.submit(request)
    }

    func cancelRequest() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier) }

    var refresh: BackgroundRefresh {
        switch UIApplication.shared.backgroundRefreshStatus {
        case .denied: .off
        case .restricted: .restricted
        default: .on
        }
    }
}

private final class SystemCheckTime: CheckTime {
    private let task: BGTask
    var isOver: @MainActor () -> Void = {}

    init(_ task: BGTask) {
        self.task = task
        // iOS may call it on any thread.
        task.expirationHandler = { @Sendable [weak self] in Task { @MainActor in self?.isOver() } }
    }

    func end(success: Bool) { task.setTaskCompleted(success: success) }
}
