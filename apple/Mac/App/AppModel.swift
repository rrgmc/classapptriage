import AppKit
import ClassApp
import Observation
import TriageKit

/// Everything that lives as long as the app.
///
/// Each feature has a model of its own here, in its own folder. `start()` runs once, after the launch.
@Observable
final class AppModel {
    static let shared = AppModel()
    static let mainWindowID = "main"

    let services: TriageServices
    let window: MainWindowModel
    let backgroundChecks: BackgroundChecks

    let notifications: NotificationsModel
    let rules: RulesModel
    let openAtLogin = OpenAtLoginModel()

    /// Opens the demo. Nil inside it.
    @ObservationIgnored var startDemo: (() -> Void)?
    /// Goes back from the demo to the sign-in. Nil outside it.
    @ObservationIgnored var exitDemo: (() -> Void)?
    @ObservationIgnored private var updateChecks: Task<Void, Never>?

    init(environment: TriageEnvironment? = nil, isDemo: Bool = false) {
        services = TriageServices(environment ?? Self.defaultEnvironment())
        window = MainWindowModel(services: services, isDemo: isDemo)
        backgroundChecks = BackgroundChecks(services: services)
        notifications = NotificationsModel()
        rules = RulesModel(services: services)
    }

    func start() {
        notifications.start(self)
        backgroundChecks.start()
        runUpdateChecks()
        Task {
            await services.start()
            #if DEBUG
                await InventedMode.appDidStart(self)
            #endif
        }
    }

    private func runUpdateChecks() { updateChecks = Task { await services.updates.run() } }

    /// Keeps the app quiet while the demo runs. It is signed out then, so it only looks for its updates.
    func pause() { updateChecks?.cancel() }

    func resume() {
        notifications.center.activate()
        runUpdateChecks()
    }

    /// Ends what runs by itself. The model cannot start again.
    func stop() {
        updateChecks?.cancel()
        backgroundChecks.stop()
        notifications.stop()
    }

    private static func defaultEnvironment() -> TriageEnvironment {
        #if DEBUG
            if let invented = InventedMode.environment { return invented }
        #endif
        let bundleID = Bundle.main.bundleIdentifier ?? "com.rrgmc.classapptriage"
        var environment = TriageEnvironment(
            folder: .applicationSupportDirectory.appending(path: bundleID),
            tokenStore: KeychainTokenStore(service: bundleID))
        environment.clientConfiguration.locale = Self.serverLanguage
        environment.clientConfiguration.timeZoneOffset = TimeZone.current.secondsFromGMT() / 60
        environment.clientConfiguration.userAgent = "classapptriage-mac/\(Self.version)"
        environment.updates = .github(currentVersion: Self.version)
        return environment
    }

    /// The language of the server's messages, which follows the language of the app.
    static var serverLanguage: String {
        Bundle.main.preferredLocalizations.first?.hasPrefix("pt") == true ? "pt" : "en"
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}
