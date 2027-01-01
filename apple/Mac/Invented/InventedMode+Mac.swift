#if DEBUG
    import AppKit
    import TriageKit

    extension InventedMode {
        /// The environment with what only the Mac app has. Nil when the app uses the real server.
        static var macEnvironment: TriageEnvironment? {
            var environment = environment
            environment?.updates = value(of: "--update").map(inventedUpdate)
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
