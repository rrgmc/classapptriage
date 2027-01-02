import Foundation
import Testing
import os

@testable import TriageKit

@MainActor
@Suite struct AppUpdatesTests {
    /// The latest release on GitHub.
    private final class Release: Sendable {
        let manifest = OSAllocatedUnfairLock<String?>(initialState: nil)
        let fetches = OSAllocatedUnfairLock(initialState: 0)

        func fetch() -> String? {
            fetches.withLock { $0 += 1 }
            return manifest.withLock { $0 }
        }

        func publish(_ version: String) {
            manifest.withLock {
                $0 = """
                    {"schema": 1, "version": "\(version)", "url": "https://example.com/releases/v\(version)",
                     "notes": "### Added\\n\\n- **New:** `things`.",
                     "assets": {"macos": {"url": "https://example.com/app.dmg"},
                                "android": {"url": "https://example.com/app.apk"}}}
                    """
            }
        }
    }

    private let workspace = Workspace()
    private let release = Release()
    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_000_000_000)

    init() { release.publish("1.2.0") }

    /// A start of the app.
    private func updates(_ version: String = "1.1.0") -> AppUpdates {
        let release = release
        return AppUpdates(
            settings: AppSettings(defaults: workspace.defaults),
            source: .init(currentVersion: version) { release.fetch() })
    }

    /// What "Download" opens: the file for this system or, without one, the page of the release. The iPhone app
    /// never checks.
    private var download: URL {
        #if os(macOS)
            URL(string: "https://example.com/app.dmg")!
        #else
            URL(string: "https://example.com/releases/v1.2.0")!
        #endif
    }

    @Test func aNewerVersionIsAnnounced() async {
        let updates = updates()
        #expect(updates.announced == nil)
        await updates.checkIfDue(now: start)
        #expect(
            updates.announced
                == AppUpdate(
                    version: "1.2.0", notes: "Added\n\n• New: things.", downloadURL: download))
    }

    @Test func itAsksOnceADay() async {
        let updates = updates()
        await updates.checkIfDue(now: start)
        await updates.checkIfDue(now: start + day - 1)
        await self.updates().checkIfDue(now: start + day - 1)
        #expect(release.fetches.withLock { $0 } == 1)
        await updates.checkIfDue(now: start + day)
        #expect(release.fetches.withLock { $0 } == 2)
        // The clock was set back.
        await updates.checkIfDue(now: start - day)
        #expect(release.fetches.withLock { $0 } == 3)
    }

    @Test(arguments: [nil, "not JSON", #"{"schema": 2, "version": "3.0.0", "url": "https://example.com"}"#])
    func aFailedCheckKeepsTheLastManifestAndWaitsADay(answer: String?) async {
        let updates = updates()
        await updates.checkIfDue(now: start)
        release.manifest.withLock { $0 = answer }
        await updates.checkIfDue(now: start + day)
        #expect(updates.newest?.version == "1.2.0")
        await updates.checkIfDue(now: start + day + 60)
        #expect(release.fetches.withLock { $0 } == 2)
    }

    @Test func aRestartKnowsTheVersionUntilTheAppIsUpdated() async {
        await updates().checkIfDue(now: start)
        #expect(updates().announced?.version == "1.2.0")
        #expect(updates("1.2.0-rc.1").announced?.version == "1.2.0")
        #expect(updates("1.2.0").newest == nil)
    }

    @Test func aVersionIsAnnouncedOnce() async {
        let updates = updates()
        await updates.checkIfDue(now: start)
        updates.dismiss()
        #expect(updates.announced == nil)
        // The settings still offer it.
        #expect(updates.newest?.version == "1.2.0")
        #expect(self.updates().announced == nil)
        release.publish("1.10.0")
        await updates.checkIfDue(now: start + day)
        #expect(updates.announced?.version == "1.10.0")
    }

    @Test func turnedOffItAsksAndSaysNothing() async {
        let updates = updates()
        await updates.checkIfDue(now: start)
        await updates.setEnabled(false)
        #expect(updates.newest == nil)
        await self.updates().checkIfDue(now: start + 2 * day)
        #expect(release.fetches.withLock { $0 } == 1)
        // The last check is years away from the clock of the test's Mac, so this asks at once.
        await updates.setEnabled(true)
        #expect(updates.newest?.version == "1.2.0")
        #expect(release.fetches.withLock { $0 } == 2)
    }

    @Test func aBuildWithoutAReleaseVersionNeverAsks() async {
        #expect(AppUpdates.Source.github(currentVersion: "0.0.0") == nil)
        #expect(AppUpdates.Source.github(currentVersion: "1.0.0") != nil)
        let updates = AppUpdates(settings: AppSettings(defaults: workspace.defaults), source: nil)
        await updates.run()
        #expect(!updates.canCheck)
    }
}
