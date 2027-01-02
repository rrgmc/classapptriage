#if DEBUG
    import TriageKit

    /// Searches, selects and changes messages at the start, for the pictures. `apple/README.md` lists the arguments.
    enum InventedActions {
        static func run(_ screen: MainScreenModel) async {
            if let query = InventedMode.value(of: "--search") {
                screen.tab = .search
                screen.search.query = query
                await screen.search.run(in: screen.inbox)
            }
            if let ids = InventedMode.value(of: "--select") {
                let ids = Set(ids.split(separator: ",").compactMap { Int($0) })
                screen.reading?.selected = []
                // As when a person taps the messages one after the other.
                try? await Task.sleep(for: .seconds(1))
                screen.reading?.selected = Set(screen.messages.map(\.key).filter { ids.contains($0.messageID) })
            }

            let actions = screen.actions
            let messages = screen.selectedMessages + [screen.reading?.reader.listed].compactMap(\.self)
            if InventedMode.has("--mark-unread") { actions.markUnread(messages) }
            if InventedMode.has("--delete") { actions.delete(messages) }
            // As in the app, a command ends the selection.
            if InventedMode.has("--mark-unread") || InventedMode.has("--delete") { screen.reading?.selected = nil }
            await actions.waitUntilDone()
            await InventedMode.misbehave(screen.services)

            if InventedMode.has("--delete-all") { actions.askToDeleteAll() }
            if InventedMode.has("--too-late") {
                actions.forgetDeletions()
                actions.cameTooLate = true
            }
        }
    }
#endif
