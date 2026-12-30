import Foundation
import Observation
import UpdateCheck

/// A newer version of the app.
public struct AppUpdate: Equatable, Sendable {
    public let version: String
    /// What is new, as plain text. Can be empty.
    public let notes: String
    /// The download for this system, or the page of the release when it has none.
    public let downloadURL: URL
}

/// Tells when a newer version of the app is out. The browser downloads it. A check that fails says nothing.
@MainActor @Observable
public final class AppUpdates {
    /// The version that runs, and where to read about the latest one.
    public struct Source: Sendable {
        let currentVersion: String
        /// The text of the latest release's `update.json`. Nil when it can't be read.
        let fetch: @Sendable () async -> String?

        public init(currentVersion: String, fetch: @escaping @Sendable () async -> String?) {
            self.currentVersion = currentVersion
            self.fetch = fetch
        }

        /// The releases on GitHub. Nil for a build without the version of a release, such as a debug build:
        /// it has nothing to compare.
        public static func github(currentVersion: String) -> Source? {
            guard !currentVersion.hasPrefix("0.0.0"),
                let manifest = UpdateChecker.manifestURL(owner: "rrgmc", repo: "classapptriage")
            else { return nil }
            let checker = UpdateChecker(
                appName: "classapptriage-mac", currentVersion: currentVersion, manifest: manifest)
            // `AppUpdates` decides when it is time, so this always asks.
            return Source(currentVersion: currentVersion) { await checker.check(UpdateCheckState(), .manual).manifest }
        }
    }

    private let settings: AppSettings
    private let source: Source?
    @ObservationIgnored private var isChecking = false

    init(settings: AppSettings, source: Source?) {
        self.settings = settings
        self.source = source
    }

    /// Whether this build can look for a newer version.
    public var canCheck: Bool { source != nil }
    public var currentVersion: String { source?.currentVersion ?? "" }

    public var isEnabled: Bool { settings.updateState.isEnabled }

    public func setEnabled(_ isOn: Bool) async {
        settings.updateState.isEnabled = isOn
        await checkIfDue()
    }

    /// The newest version that is known, when it is newer than this one. Nil while the check is off.
    public var newest: AppUpdate? { update(.manual) }
    /// The newest version, until the person has answered the notice about it.
    public var announced: AppUpdate? { update(.automatic) }

    /// The person has answered the notice. It does not come again for this version.
    public func dismiss() {
        if let newest { settings.updateState.skippedVersion = newest.version }
    }

    /// Looks once a day while the app runs.
    public func run() async {
        guard canCheck else { return }
        while !Task.isCancelled {
            await checkIfDue()
            try? await Task.sleep(for: .seconds(60 * 60), tolerance: .seconds(10 * 60))
        }
    }

    /// Looks for a newer version when a day has passed since the last time.
    func checkIfDue(now: Date = .now) async {
        guard let source, !isChecking, settings.updateState.isDue(.automatic, at: now) else { return }
        isChecking = true
        defer { isChecking = false }
        // Before the request, so that a Mac without a connection does not ask at each start.
        settings.updateState.lastCheck = now
        guard let text = await source.fetch(), UpdateManifest(text) != nil else { return }
        settings.updateManifest = text
    }

    /// Only an automatic trigger leaves out the version that the person dismissed.
    private func update(_ trigger: UpdateTrigger) -> AppUpdate? {
        let state = settings.updateState
        guard let source, state.isEnabled, let manifest = settings.updateManifest.flatMap(UpdateManifest.init),
            let update = Update(manifest, currentVersion: source.currentVersion, state: state, trigger: trigger)
        else { return nil }
        return AppUpdate(version: update.version, notes: plainNotes(update.notes), downloadURL: update.downloadURL)
    }
}

/// What the app remembers about its newer versions. It stays after a logout.
extension AppSettings {
    var updateState: UpdateCheckState {
        get {
            let data: Data? = value("updateCheck", default: nil)
            return data.flatMap { try? JSONDecoder().decode(UpdateCheckState.self, from: $0) } ?? UpdateCheckState()
        }
        set { set(try? JSONEncoder().encode(newValue), for: "updateCheck") }
    }

    /// The text of the last manifest, so that a newer version is still known after a restart.
    var updateManifest: String? {
        get { value("updateManifest", default: nil) }
        set { set(newValue, for: "updateManifest") }
    }
}
