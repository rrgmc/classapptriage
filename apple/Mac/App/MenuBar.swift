import SwiftUI

/// The menu bar. Each feature has its items in its own folder, and one line here.
struct MenuBar: Commands {
    let app: AppModel

    var body: some Commands {
        // The menu of the app.
        CommandGroup(replacing: .appInfo) { AboutMenuItem() }

        // The File menu.
        CommandGroup(replacing: .newItem) {
            SyncMenuItems(app: app)
            Divider()
            AccountMenuItems(app: app)
        }
        CommandGroup(replacing: .printItem) { PrintMenuItems() }

        // The Edit menu. Undo and Redo are those of the window's undo manager.
        CommandGroup(after: .textEditing) { SearchMenuItems() }

        // The View menu.
        SidebarCommands()
        ToolbarCommands()

        CommandMenu(Text(.App.menuMailbox)) {
            MailboxMenuItems()
            Divider()
            ActionsMailboxMenuItems()
            MessageListMenuItems()
        }
        CommandMenu(Text(.App.menuMessage)) {
            ActionsMenuItems()
            RulesMessageMenuItems()
            MomentsMenuItems()
            SharingMenuItems()
            ReaderMenuItems()
        }
        CommandGroup(replacing: .help) {
            Link(destination: URL(string: "https://github.com/rrgmc/classapptriage#readme")!) {
                Text(.App.help(name: String(localized: .App.appName)))
            }
            Divider()
            AboutHelpMenuItems()
        }
        #if DEBUG
            InventedCommands()
        #endif
    }
}
