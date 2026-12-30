import ClassApp
import Foundation
import Observation

/// Runs the syncs one after the other, and keeps their state for the screens.
@MainActor @Observable
public final class SyncController {
    /// Nil while no sync is running.
    public private(set) var progress: SyncProgress?
    /// The problem of the last sync, or nil when it went well.
    public private(set) var problem: SyncProblem?
    /// When a sync last went well in this run of the app.
    public private(set) var lastSuccess: Date?
    public private(set) var isOnline = true

    public var isSyncing: Bool { progress != nil }

    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let account: AccountSession
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let connection: any ConnectionMonitor
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var runsAgain = false
    @ObservationIgnored private var observers: [(SyncReport) -> Void] = []

    init(
        engine: SyncEngine, account: AccountSession, settings: AppSettings, connection: any ConnectionMonitor
    ) {
        self.engine = engine
        self.account = account
        self.settings = settings
        self.connection = connection
    }

    /// Runs `action` after each sync, also after one with a problem.
    public func afterSync(_ action: @escaping (SyncReport) -> Void) { observers.append(action) }

    /// Follows the connection, and syncs when it comes back.
    func start() {
        let states = connection.states()
        Task { [weak self] in
            for await isOnline in states {
                guard let self else { return }
                let cameBack = isOnline && !self.isOnline
                self.isOnline = isOnline
                if cameBack { self.sync() }
            }
        }
    }

    /// Starts a sync. When one is running, it goes on, and with `again` another one follows it.
    public func sync(again: Bool = false) {
        guard account.client != nil else { return }
        if task != nil {
            runsAgain = runsAgain || again
            return
        }
        // Set here, so that the screen changes at once.
        progress = .messages
        task = Task { [weak self] in
            repeat {
                self?.runsAgain = false
                await self?.runOnce()
            } while self?.runsAgain == true && !Task.isCancelled
            self?.progress = nil
            self?.task = nil
        }
    }

    /// Waits for the running sync, if there is one.
    public func waitUntilDone() async { await task?.value }

    /// Stops the running sync and waits for its end.
    func stop() async {
        runsAgain = false
        task?.cancel()
        await task?.value
    }

    /// Forgets the state of the last syncs.
    func reset() {
        problem = nil
        lastSuccess = nil
    }

    private func runOnce() async {
        guard let client = account.client else { return }
        progress = .messages
        do {
            let report = try await engine.run(with: client, messagesToLoad: settings.messagesToLoad) {
                [weak self] step in
                await self?.show(step)
            }
            if let viewer = report.viewer { try? await account.update(fullname: viewer.fullname, userID: viewer.id) }
            problem = report.problem
            if report.problem == nil { lastSuccess = .now }
            if report.problem == .sessionExpired { account.expire() }
            for observer in observers { observer(report) }
        } catch {
            // It was stopped.
        }
    }

    private func show(_ step: SyncProgress) {
        if task != nil { progress = step }
    }
}
