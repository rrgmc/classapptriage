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

    let actions: ActionsModel
    let notifications: NotificationsModel
    let rules: RulesModel
    let openAtLogin = OpenAtLoginModel()

    init(environment: TriageEnvironment? = nil) {
        var environment = environment ?? Self.defaultEnvironment()
        let actions = ActionsModel()
        environment.changeSender = actions.sender
        services = TriageServices(environment)
        window = MainWindowModel(services: services)
        backgroundChecks = BackgroundChecks(services: services)
        self.actions = actions
        notifications = NotificationsModel()
        rules = RulesModel(services: services)
    }

    func start() {
        actions.start(self)
        notifications.start(self)
        backgroundChecks.start()
        Task {
            await services.start()
            #if DEBUG
                await InventedMode.appDidStart(self)
            #endif
        }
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
