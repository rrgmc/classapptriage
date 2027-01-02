import SwiftUI
import TriageKit

/// How many of the newest messages of each inbox are loaded.
struct MessagesToLoadSection: View {
    let services: TriageServices

    var body: some View {
        Section {
            Picker(.Settings.messagesToLoad, selection: count) {
                ForEach(AppSettings.messageCounts, id: \.self) { Text($0, format: .number).tag($0) }
            }
        } footer: {
            Text(.Settings.messagesToLoadHelp)
        }
    }

    private var count: Binding<Int> {
        Binding {
            services.settings.messagesToLoad
        } set: { count in
            Task { await services.setMessagesToLoad(count) }
        }
    }
}
