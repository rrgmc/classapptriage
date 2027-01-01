import AppKit
import Observation
import TriageKit

/// Checks for messages at an interval, and when the Mac wakes up.
///
/// The system chooses the exact moment, so that the checks cost little energy. They also run while no
/// window is open.
final class BackgroundChecks {
    private let services: TriageServices
    private var scheduler: NSBackgroundActivityScheduler?
    private var tasks: [Task<Void, Never>] = []

    init(services: TriageServices) { self.services = services }

    func start() {
        let settings = services.settings
        tasks.append(Task { [weak self] in
            for await interval in Observations({ settings.checkInterval }) { self?.schedule(interval) }
        })
        tasks.append(Task { [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification)
                .map({ _ in })
            {
                self?.services.sync.sync()
            }
        })
    }

    func stop() {
        for task in tasks { task.cancel() }
        tasks = []
        scheduler?.invalidate()
        scheduler = nil
    }

    private func schedule(_ interval: CheckInterval) {
        scheduler?.invalidate()
        scheduler = nil
        guard let seconds = interval.seconds else { return }
        let scheduler = NSBackgroundActivityScheduler(
            identifier: (Bundle.main.bundleIdentifier ?? "") + ".check-messages")
        scheduler.repeats = true
        scheduler.interval = seconds
        scheduler.tolerance = seconds / 4
        scheduler.qualityOfService = .utility
        let sync = services.sync
        scheduler.schedule { @Sendable completion in
            let completion = UncheckedCompletion(call: completion)
            Task { @MainActor in
                sync.sync()
                await sync.waitUntilDone()
                completion.call(.finished)
            }
        }
        self.scheduler = scheduler
    }
}

/// The scheduler's completion handler may be called on any thread.
private nonisolated struct UncheckedCompletion: @unchecked Sendable {
    let call: NSBackgroundActivityScheduler.CompletionHandler
}
