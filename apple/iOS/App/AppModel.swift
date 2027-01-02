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
    let notifications: NotificationsModel
    let sendAfterLeaving: SendAfterLeaving
    /// Nil in the demo, which never runs in the background.
    let backgroundChecks: BackgroundChecks?

    /// Whether the person sees the app. iOS can also start it, or let it go on, without a screen.
    @ObservationIgnored private(set) var isInFront = false
    @ObservationIgnored private var wasLeft = false
    @ObservationIgnored private let tokenStore: any TokenStore
    @ObservationIgnored private var logoutObserver: Task<Void, Never>?
    /// Opens the demo. Nil inside it.
    @ObservationIgnored var startDemo: (() -> Void)?
    /// Goes back from the demo to the sign-in. Nil outside it.
    @ObservationIgnored var exitDemo: (() -> Void)?

    init(environment: TriageEnvironment? = nil, isDemo: Bool = false) {
        let environment = environment ?? Self.defaultEnvironment()
        tokenStore = environment.tokenStore
        services = TriageServices(environment)
        screen = MainScreenModel(services: services, isDemo: isDemo)
        rules = RulesModel(services: services)
        notifications = NotificationsModel()
        sendAfterLeaving = SendAfterLeaving(services: services, actions: screen.actions)
        backgroundChecks = isDemo ? nil : BackgroundChecks(services: services, notifications: notifications)
    }

    /// Reads what is stored. The first sync waits until the person sees the app, because iOS may have started it only
    /// for a background check. The demo never starts that way.
    func start() {
        notifications.messageIsGone = { [screen] in screen.showMessageIsGone() }
        notifications.start(self)
        let canSync = { [weak self] in self?.isInFront == true || self?.screen.isDemo == true }
        services.sync.loadsContents = canSync()
        let starting = Task { [services, tokenStore] in
            if await FirstUnlock.wait(for: tokenStore) { services.rules.reload() }
            await services.start(syncing: false)
            if canSync() { services.sync.sync() }
        }
        backgroundChecks?.start(self, after: starting)
        logoutObserver = Task { [screen] in await screen.followAccount() }
        #if DEBUG
            Task {
                await starting.value
                await InventedStart.run(self)
            }
        #endif
    }

    /// The person opened the app, or came back to it.
    func personCame() {
        isInFront = true
        sendAfterLeaving.personCameBack()
        services.sync.loadsContents = true
        // A sync from before may have lost its connection while the app stood still, so another one follows it. During
        // the start there is no session yet, and `start()` syncs.
        services.sync.sync(again: wasLeft)
        wasLeft = false
    }

    func personLeft() {
        isInFront = false
        wasLeft = true
        // iOS stops the app soon.
        services.sync.loadsContents = false
        sendAfterLeaving.personLeft()
        backgroundChecks?.personLeft()
    }

    // A feature that runs by itself, such as the notifications, stops and starts here.

    /// Keeps the app quiet while the demo runs. It is signed out then.
    func pause() {}

    func resume() { notifications.center.activate() }

    /// Ends what runs by itself. The model cannot start again.
    func stop() {
        logoutObserver?.cancel()
        sendAfterLeaving.stop()
        backgroundChecks?.stop()
        notifications.stop()
    }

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
