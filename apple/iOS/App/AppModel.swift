import ClassApp
import Foundation
import Observation
import TriageKit

/// Everything that lives as long as the app.
///
/// Each feature has a model of its own here, in its own folder. `start()` runs once, after the launch.
/// `AppHost` and `DemoSession` in `Shared/` also use this type.
@Observable
final class AppModel {
    static let shared = AppModel()

    let services: TriageServices
    let screen: MainScreenModel
    let rules: RulesModel
    let sendAfterLeaving: SendAfterLeaving

    /// Opens the demo. Nil inside it.
    @ObservationIgnored var startDemo: (() -> Void)?
    /// Goes back from the demo to the sign-in. Nil outside it.
    @ObservationIgnored var exitDemo: (() -> Void)?

    init(environment: TriageEnvironment? = nil, isDemo: Bool = false) {
        services = TriageServices(environment ?? Self.defaultEnvironment())
        screen = MainScreenModel(services: services, isDemo: isDemo)
        rules = RulesModel(services: services)
        sendAfterLeaving = SendAfterLeaving(services: services, actions: screen.actions)
    }

    func start() {
        Task {
            await services.start()
            #if DEBUG
                await InventedStart.run(self)
            #endif
        }
    }

    // A feature that runs by itself, such as the notifications, stops and starts here.

    /// Keeps the app quiet while the demo runs. It is signed out then.
    func pause() {}

    func resume() {}

    /// Ends what runs by itself. The model cannot start again.
    func stop() { sendAfterLeaving.stop() }

    private static func defaultEnvironment() -> TriageEnvironment {
        #if DEBUG
            if let invented = InventedMode.environment { return invented }
        #endif
        let bundleID = Bundle.main.bundleIdentifier ?? "com.rrgmc.classapptriage"
        let folder = URL.applicationSupportDirectory.appending(path: bundleID)
        let tokenStore = KeychainTokenStore(service: bundleID)
        FirstStart.forgetOldSession(in: tokenStore, folder: folder)
        // It has no `updates`: the system updates the app.
        var environment = TriageEnvironment(folder: folder, tokenStore: tokenStore)
        environment.clientConfiguration.locale = serverLanguage
        environment.clientConfiguration.timeZoneOffset = TimeZone.current.secondsFromGMT() / 60
        environment.clientConfiguration.userAgent = "classapptriage-ios/\(version)"
        return environment
    }
}
