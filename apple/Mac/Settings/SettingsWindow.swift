import SwiftUI

/// The settings. A feature adds its pane here, and keeps the pane itself in its own folder.
///
/// The pane for notifications goes between the rules and the account, with the symbol "bell.badge".
struct SettingsWindow: View {
    var body: some View {
        TabView {
            Tab(.Settings.general, systemImage: "gearshape") { GeneralPane() }
            Tab(.Settings.rules, systemImage: "line.3.horizontal.decrease.circle") { RulesPane() }
            Tab(.Settings.account, systemImage: "person.crop.circle") { AccountPane() }
        }
        .frame(width: 520, height: 420)
    }
}
