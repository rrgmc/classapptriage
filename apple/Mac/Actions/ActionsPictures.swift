#if DEBUG
    import InventedClassApp
    import TriageKit

    extension PictureMode {
        /// Changes the selected messages before the picture, and then makes the server misbehave.
        static func prepareActions(_ app: AppModel) async {
            let actions = app.window.actions
            if InventedMode.has("--mark-unread") { actions.markUnread(app.window.selectedMessages) }
            if InventedMode.has("--delete") { actions.delete(app.window.selectedMessages) }
            await actions.waitUntilDone()

            var behavior = InventedMode.server.behavior
            switch InventedMode.value(of: "--then") {
            case "offline": behavior.isOffline = true
            case "expired": behavior.isSessionExpired = true
            case "reject": behavior.rejectsChanges = true
            case "faulty": behavior.hasFaultyChanges = true
            default: break
            }
            if behavior != InventedMode.server.behavior {
                InventedMode.server.behavior = behavior
                app.services.sync.sync()
                await app.services.sync.waitUntilDone()
            }
            await app.services.library.reload()

            if InventedMode.has("--delete-all") { actions.askToDeleteAll() }
            if InventedMode.has("--too-late") { actions.cameTooLate = true }
        }
    }
#endif
