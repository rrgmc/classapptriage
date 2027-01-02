import ClassApp
import Foundation
import InventedClassApp
import TriageKit

/// The app with invented messages, which a person without an account can try.
///
/// It has a server in memory, and its own folder, settings and rules. It never connects to ClassApp, and never
/// reads the Keychain or the data of the real app.
final class DemoSession {
    private static let suite = "demo"
    /// Each demo has a folder of its own in here.
    private static let folders = URL.temporaryDirectory.appending(path: "Demo")
    /// Deletes what earlier runs of the app left. Later, a database in there can still be open.
    private static let removeLeftovers: Void = { try? FileManager.default.removeItem(at: folders) }()

    let server = InventedServer()
    let model: AppModel
    private var news: Task<Void, Never>?

    /// Every demo starts with the same messages, whatever the last one left.
    init() {
        Self.removeLeftovers
        Self.removeSettings()
        var environment = server.environment(
            folder: Self.folders.appending(path: UUID().uuidString), defaults: UserDefaults(suiteName: Self.suite)!,
            tokenStore: MemoryTokenStore(InventedServer.signedIn))
        environment.clientConfiguration.locale = AppModel.serverLanguage
        Self.saveRules(in: environment)
        model = AppModel(environment: environment, isDemo: true)
        model.services.settings.selectedMailbox = Mailbox(inboxID: inboxID, kind: .important)
    }

    /// Before there is a model: the list in the settings reads the rules only once.
    static func saveRules(in environment: TriageEnvironment) {
        try? RulesStore(folder: environment.folder.appending(path: "Rules")).save(InventedServer.demoRules)
    }

    /// The school whose messages are in the language of the app.
    var inboxID: Int { InventedServer.inboxID(language: AppModel.serverLanguage) }

    /// A new message arrives after `newsDelay`, so that a notification can be seen.
    func start(newsDelay: Duration = .seconds(30)) {
        model.start()
        news = Task { [weak self] in
            try? await Task.sleep(for: newsDelay)
            guard !Task.isCancelled, let self else { return }
            let inboxID = inboxID
            server.update { $0.addNews(inboxID: inboxID) }
            model.services.sync.sync(again: true)
        }
    }

    /// Ends everything that runs, and deletes the messages, the files and the settings.
    func stop() async {
        news?.cancel()
        model.stop()
        try? await model.services.signOut()
        Self.removeSettings()
    }

    private static func removeSettings() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }
}

/// A login that opens the demo from the sign-in form, for a form that asks for one, such as that of a store.
/// It is no account: nothing is sent.
enum DemoLogin {
    static func matches(login: String, password: String) -> Bool {
        login.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "demo" && password == "demo"
    }
}
