#if DEBUG
    import InventedClassApp
    import SwiftUI

    /// A menu that makes the invented server misbehave. Its words are only in English.
    struct InventedCommands: Commands {
        var body: some Commands {
            if InventedMode.isOn {
                CommandMenu(Text(verbatim: "Invented")) { InventedMenuItems(server: InventedMode.server) }
            }
        }
    }
#endif
