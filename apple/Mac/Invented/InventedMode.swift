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
            // Every debug build shares these. Two that run at the same time need different names.
            let suffix = value(of: "--data").map { "-\($0)" } ?? ""
            let folder = URL.temporaryDirectory.appending(path: "Invented" + suffix)
            let suite = "invented" + suffix
            if !has("--keep") {
                try? FileManager.default.removeItem(at: folder)
                UserDefaults.standard.removePersistentDomain(forName: suite)
            }
            var environment = server.environment(
                folder: folder, defaults: UserDefaults(suiteName: suite)!,
                tokenStore: MemoryTokenStore(has("--signed-out") ? nil : InventedServer.signedIn))
            environment.clientConfiguration.locale = AppModel.serverLanguage
            environment.updates = value(of: "--update").map(inventedUpdate)
            if !has("--signed-out") { AppSettings(defaults: environment.defaults).lastLogin = InventedServer.signedIn.login }
            if has("--demo-rules") { DemoSession.saveRules(in: environment) }
            return environment
        }

        /// A release of the app that does not exist.
        private static func inventedUpdate(version: String) -> AppUpdates.Source {
            let manifest = """
                {"schema": 1, "version": "\(version)", "url": "https://example.com/releases/v\(version)", "assets": {},
                 "notes": "### Added\\n\\n- **Mac:** invented things, such as `this one`.\\n- Android: more of them, with \
                a line that is long enough to need a second one.\\n\\n### Fixed\\n\\n- Nothing that was real."}
                """
            return AppUpdates.Source(currentVersion: "1.0.0") { manifest }
        }

        /// Keeps the tests and the pictures from taking the focus and from showing their windows.
        static func prepareApp() {
            if PictureMode.isOn { NSApp.setActivationPolicy(.accessory) }
            QuietWindows.prepare()
        }

        static func appDidStart(_ app: AppModel) async {
            if PictureMode.isOn { await PictureMode.run(app) }
        }
    }
#endif
