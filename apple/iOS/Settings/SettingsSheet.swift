import SwiftUI
import TriageKit

/// The settings. Each feature has its section in its own folder, and one line here.
struct SettingsSheet: View {
    let screen: MainScreenModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                RulesSection()
                MessagesToLoadSection(services: screen.services)
                NotificationsSections()
                AccountSections(services: screen.services)
                AboutSection()
                #if DEBUG
                    if InventedMode.isOn, !screen.isDemo { InventedSection() }
                #endif
            }
            .navigationTitle(Text(.Settings.title))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton { dismiss() } }
            }
        }
    }
}

struct SettingsToolbarItem: ToolbarContent {
    let screen: MainScreenModel
    var placement = ToolbarItemPlacement.topBarLeading

    var body: some ToolbarContent {
        ToolbarItem(placement: placement) {
            Button(.Settings.title, systemImage: "gear") { screen.isInSettings = true }
        }
    }
}
