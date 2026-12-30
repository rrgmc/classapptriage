#if DEBUG
    import AppKit
    import ClassApp
    import InventedClassApp
    import TriageKit

    /// Runs the app with a server in memory, for `--invented` and for the tests. It never connects to
    /// ClassApp, and never reads the Keychain or the data of the real app.
    ///
    /// `apple/README.md` lists the arguments.
    enum InventedMode {
        private static let arguments = CommandLine.arguments
        static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        static let isOn = isTesting || has("--invented")

        static let server: InventedServer = {
            var behavior = InventedServer.Behavior()
            behavior.isOffline = has("--offline")
            behavior.isSessionExpired = has("--expired")
            behavior.rejectsChanges = has("--reject")
            if has("--slow") { behavior.delay = .seconds(3) }
            return InventedServer(behavior: behavior)
        }()

        static func has(_ argument: String) -> Bool { arguments.contains(argument) }

        /// The value of an argument such as `--message=1001`. A value of its own, without the name and "=",
        /// would not work: the system takes it for a file to open, and then opens no window.
        static func value(of argument: String) -> String? {
            arguments.first { $0.hasPrefix(argument + "=") }.map { String($0.dropFirst(argument.count + 1)) }
        }

        /// Nil when the app uses the real server.
        static var environment: TriageEnvironment? {
            guard isOn else { return nil }
            // Apps that run at the same time need `--data` with names of their own.
            let name = value(of: "--data") ?? ""
            let folder = URL.temporaryDirectory.appending(path: "Invented" + name)
            let suite = "invented" + name
            if !has("--keep") {
                try? FileManager.default.removeItem(at: folder)
                UserDefaults.standard.removePersistentDomain(forName: suite)
            }
            var environment = server.environment(
                folder: folder, defaults: UserDefaults(suiteName: suite)!,
                tokenStore: MemoryTokenStore(has("--signed-out") ? nil : InventedServer.signedIn))
            environment.clientConfiguration.locale = AppModel.serverLanguage
            if !has("--signed-out") { AppSettings(defaults: environment.defaults).lastLogin = InventedServer.signedIn.login }
            return environment
        }

        /// Keeps the tests and the pictures from taking the focus.
        static func prepareApp() {
            if isTesting || PictureMode.isOn { NSApp.setActivationPolicy(.accessory) }
        }

        static func appDidStart(_ app: AppModel) async {
            if PictureMode.isOn { await PictureMode.run(app) }
        }
    }
#endif
