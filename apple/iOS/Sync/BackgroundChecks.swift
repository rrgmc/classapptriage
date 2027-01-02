import Foundation
import Observation
import TriageKit

extension AppSettings {
    /// Whether the app looks for messages while it is not open. iOS chooses when.
    var checksInBackground: Bool {
        get { value("checksInBackground", default: true) }
        set { set(newValue, for: "checksInBackground") }
    }
}

/// Looks for new messages while the app is not open.
///
/// A check sends the changes that are due, loads the lists and notifies the new Important messages. It never loads the
/// content of a message. iOS can start the app for it without a screen, also while the iPhone is locked, so nothing
/// here may use a view.
@Observable
final class BackgroundChecks {
    /// iOS waits at least this long, and often for hours.
    static let pause: TimeInterval = 15 * 60

    /// Whether iOS lets the app check, for the settings.
    private(set) var refresh = BackgroundRefresh.on

    @ObservationIgnored let scheduler: any CheckScheduler
    @ObservationIgnored private let services: TriageServices
    @ObservationIgnored private let notifications: NotificationsModel
    @ObservationIgnored private weak var app: AppModel?
    /// Reads the stored messages and the session. Nil until the app starts, which a demo delays.
    @ObservationIgnored private var starting: Task<Void, Never>?
    @ObservationIgnored private var observer: Task<Void, Never>?

    init(services: TriageServices, notifications: NotificationsModel, scheduler: (any CheckScheduler)? = nil) {
        self.services = services
        self.notifications = notifications
        self.scheduler = scheduler ?? Self.defaultScheduler()
    }

    private static func defaultScheduler() -> any CheckScheduler {
        #if DEBUG
            if InventedMode.isOn { return InventedCheckScheduler(refresh: InventedMode.backgroundRefresh) }
        #endif
        return SystemCheckScheduler()
    }

    /// Call it once, before the launch has finished.
    func register() { scheduler.register { [weak self] in self?.run($0) } }

    func start(_ app: AppModel, after starting: Task<Void, Never>) {
        self.app = app
        self.starting = starting
        observer = Task { [weak self] in
            guard let services = self?.services else { return }
            for await mayCheck in observedValues({ Self.mayCheck(services) }) where !mayCheck {
                self?.scheduler.cancelRequest()
            }
        }
    }

    func stop() {
        observer?.cancel()
        observer = nil
        starting = nil
        scheduler.cancelRequest()
    }

    func readRefresh() {
        let current = scheduler.refresh
        if current != refresh { refresh = current }
    }

    // MARK: - Checks

    /// An expired session cannot load anything until the person signs in again.
    private static func mayCheck(_ services: TriageServices) -> Bool {
        services.settings.checksInBackground && [.starting, .signedIn].contains(services.account.state)
    }

    func personLeft() { requestNext() }

    private func requestNext() {
        if starting != nil, Self.mayCheck(services) {
            scheduler.requestCheck(after: .now.addingTimeInterval(Self.pause))
        } else {
            scheduler.cancelRequest()
        }
    }

    private func run(_ time: any CheckTime) {
        // Now, so that a check that ends early is not the last one.
        requestNext()
        let running = Task { await check() }
        time.isOver = { running.cancel() }
        Task { time.end(success: await running.value) }
    }

    /// Returns whether the messages were loaded, or did not have to be. When it is canceled, it stops the sync, notifies
    /// what is already stored, and returns at once.
    private func check() async -> Bool {
        guard let starting else { return true }
        // The start can take long, such as before the first unlock of the iPhone.
        try? await withoutWaitingWhenCanceled { await starting.value }
        if Task.isCancelled { return false }
        guard Self.mayCheck(services) else {
            scheduler.cancelRequest()
            return true
        }
        // A sync that never ended may have left messages behind. What is stored after the first load counts as known, so
        // that what comes now counts as new.
        await notifications.notifyStoredMessages()
        let sync = services.sync
        // One that stood still since the person left has lost its connection.
        if app?.isInFront != true { sync.cancel() }
        sync.sync()
        await sync.waitUntilDone()
        let wasStopped = Task.isCancelled
        if wasStopped {
            // The person may have opened the app meanwhile. The sync is then theirs.
            if app?.isInFront != true { sync.cancel() }
            await notifications.notifyStoredMessages()
        } else {
            await notifications.waitUntilDone()
        }
        if !Self.mayCheck(services) { scheduler.cancelRequest() }
        return !wasStopped && sync.problem == nil
    }
}
