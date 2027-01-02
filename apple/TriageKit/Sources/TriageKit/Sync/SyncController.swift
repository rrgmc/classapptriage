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

    /// Whether a sync also loads the contents of messages, so that they can be read without a connection. Without
    /// them it is short, for an app that the system stops soon. A running sync follows each change.
    @ObservationIgnored public var loadsContents = true

    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let account: AccountSession
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let connection: any ConnectionMonitor
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var runsAgain = false
    /// Whether the running sync left out the contents of messages.
    @ObservationIgnored private var didSkipContents = false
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
        if let task, !task.isCancelled {
            runsAgain = runsAgain || again
            return
        }
        // One that was stopped may still be ending.
        let stopped = task
        // Set here, so that the screen changes at once.
        progress = .messages
        task = Task { [weak self] in
            await stopped?.value
            repeat {
                self?.runsAgain = false
                self?.didSkipContents = false
                await self?.runOnce()
            } while self?.hasMoreToDo == true && !Task.isCancelled
            // Another one may already have taken the place of one that was stopped.
            if Task.isCancelled { return }
            self?.progress = nil
            self?.task = nil
        }
    }

    /// Also when the contents are wanted again, after the running sync left them out.
    private var hasMoreToDo: Bool { runsAgain || (didSkipContents && loadsContents && problem == nil) }

    /// Waits for the running sync, if there is one. Canceling the caller ends the waiting, and not the sync.
    public func waitUntilDone() async {
        guard let task else { return }
        try? await withoutWaitingWhenCanceled { await task.value }
    }

    /// Stops the running sync at once, such as when the system takes the time for it back. Nothing is lost: what it
    /// stored so far stays, and the next sync brings the rest.
    public func cancel() {
        runsAgain = false
        task?.cancel()
        progress = nil
    }

    /// Stops the running sync and waits for its end.
    func stop() async {
        cancel()
        await task?.value
    }

    /// Forgets the state of the last syncs.
    func reset() {
        problem = nil
        lastSuccess = nil
    }

    private func runOnce() async {
        guard let client = account.client, !Task.isCancelled else { return }
        progress = .messages
        do {
            let report = try await engine.run(
                with: client, messagesToLoad: settings.messagesToLoad,
                loadsContents: { [weak self] in await self?.mayLoadContents() == true },
                progress: { [weak self] step in await self?.show(step) })
            if let viewer = report.viewer { try? await account.update(fullname: viewer.fullname, userID: viewer.id) }
            problem = report.problem
            if report.problem == nil { lastSuccess = .now }
            if report.problem == .sessionExpired { account.expire() }
            for observer in observers { observer(report) }
        } catch {
            // It was stopped.
        }
    }

    private func mayLoadContents() -> Bool {
        if !loadsContents { didSkipContents = true }
        return loadsContents
    }

    private func show(_ step: SyncProgress) {
        if !Task.isCancelled { progress = step }
    }
}
