import SwiftUI

/// The items of the toolbar, which the person can customize. Every item is also in the menu bar.
///
/// Each feature has its items in its own folder, and one line here. Their ids must not change: they keep
/// the person's arrangement.
struct MainToolbar: CustomizableToolbarContent {
    let window: MainWindowModel

    var body: some CustomizableToolbarContent {
        SyncToolbarItem(window: window)
        ActionsToolbarItems(window: window)
        ReaderToolbarItems(window: window)
        SharingToolbarItems(window: window)
    }
}
