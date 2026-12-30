import SwiftUI
import TriageKit

struct GeneralPane: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var settings = app.services.settings
        Form {
            OpenAtLoginSection(model: app.openAtLogin)
            UpdatesSection(updates: app.services.updates)
            Section {
                Picker(.Settings.checkInterval, selection: $settings.checkInterval) {
                    ForEach(CheckInterval.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text(.Settings.checkIntervalHelp)
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker(.Settings.messagesToLoad, selection: messagesToLoad) {
                    ForEach(AppSettings.messageCounts, id: \.self) { Text($0, format: .number).tag($0) }
                }
            } footer: {
                Text(.Settings.messagesToLoadHelp)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var messagesToLoad: Binding<Int> {
        Binding {
            app.services.settings.messagesToLoad
        } set: { count in
            Task { await app.services.setMessagesToLoad(count) }
        }
    }
}

extension CheckInterval {
    var title: LocalizedStringResource {
        switch self {
        case .fiveMinutes: .Settings.everyMinutes(count: 5)
        case .fifteenMinutes: .Settings.everyMinutes(count: 15)
        case .thirtyMinutes: .Settings.everyMinutes(count: 30)
        case .oneHour: .Settings.everyHour
        case .never: .Settings.never
        }
    }
}
