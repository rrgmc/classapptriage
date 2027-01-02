#if DEBUG
    import TriageKit

    extension PictureMode {
        /// Changes the selected messages before the picture, and then makes the server misbehave.
        static func prepareActions(_ app: AppModel) async {
            let actions = app.window.actions
            if InventedMode.has("--mark-unread") { actions.markUnread(app.window.selectedMessages) }
            if InventedMode.has("--delete") { actions.delete(app.window.selectedMessages) }
            await actions.waitUntilDone()
            await InventedMode.misbehave(app.services)

            if InventedMode.has("--delete-all") { actions.askToDeleteAll() }
            if InventedMode.has("--too-late") { actions.cameTooLate = true }
        }
    }
#endif
