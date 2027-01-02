import Observation
import TriageKit

extension AppSettings {
    /// Whether the app shows the demo, also after a restart.
    var isInDemo: Bool {
        get { value("isInDemo", default: false) }
        set { set(newValue ? true : nil, for: "isInDemo") }
    }
}

/// Chooses what the windows show: the real app or the demo.
@Observable
final class AppHost {
    static let shared = AppHost(real: .shared)

    /// What the windows show.
    private(set) var app: AppModel
    @ObservationIgnored private let real: AppModel
    @ObservationIgnored private(set) var demo: DemoSession?
    @ObservationIgnored private var isRealStarted = false

    init(real: AppModel) {
        self.real = real
        app = real
        real.startDemo = { [weak self] in self?.startDemo() }
    }

    /// Runs once, after the launch. The real app, and with it the Keychain, waits for the end of a demo.
    func start() {
        if real.services.settings.isInDemo { startDemo() } else { startReal() }
    }

    private func startReal() {
        if isRealStarted {
            real.resume()
        } else {
            isRealStarted = true
            real.start()
        }
    }

    /// Only a person who is signed out can start the demo, so it never hides real messages.
    func startDemo() {
        guard demo == nil, !isRealStarted || real.services.account.state == .signedOut else { return }
        real.services.settings.isInDemo = true
        if isRealStarted { real.pause() }
        let demo = DemoSession()
        self.demo = demo
        demo.model.exitDemo = { [weak self] in Task { await self?.exitDemo() } }
        app = demo.model
        demo.start()
    }

    func exitDemo() async {
        guard let demo else { return }
        self.demo = nil
        real.services.settings.isInDemo = false
        // The windows let go of the demo before its data goes away.
        app = real
        await demo.stop()
        // Another demo can have started meanwhile.
        if self.demo == nil { startReal() }
    }
}
