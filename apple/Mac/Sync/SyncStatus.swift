import SwiftUI
import TriageKit

/// Says at the bottom of the sidebar whether the messages are up to date.
struct SyncStatus: View {
    let window: MainWindowModel
    private var sync: SyncController { window.services.sync }

    /// The oldest of the inboxes, so that it never promises too much.
    private var lastSync: Date? {
        let dates = window.services.library.inboxes.map(\.lastSync)
        return dates.contains(nil) ? nil : dates.compactMap(\.self).min()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let progress = sync.progress {
                switch progress {
                case .messages:
                    ProgressView { Text(.Sync.checking) }
                case .contents(let done, let count):
                    ProgressView(value: Double(done), total: Double(count)) { Text(.Sync.loadingContents) }
                }
            } else if let lastSync {
                TimelineView(.everyMinute) { context in
                    if context.date.timeIntervalSince(lastSync) < 60 {
                        Text(.Sync.updatedNow)
                    } else {
                        Text(.Sync.updated(time: lastSync.formatted(.relative(presentation: .named))))
                    }
                }
                .help(lastSync.formatted(date: .complete, time: .shortened))
            }
        }
        .progressViewStyle(.linear)
        .controlSize(.small)
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// Says above the list why the messages may be old, and what can be done. It never blocks the window.
struct SyncNotice: View {
    let window: MainWindowModel
    private var services: TriageServices { window.services }

    var body: some View {
        if services.account.state != .signedIn {
            notice("person.crop.circle.badge.exclamationmark", .Sync.sessionExpired) {
                Button(.Sync.signIn) { window.isSigningIn = true }
            }
        } else if !services.sync.isOnline || services.sync.problem == .noConnection {
            notice("wifi.slash", lastLoad == nil ? .Sync.offlineEmpty : .Sync.offline) { retryButton }
        } else {
            switch services.sync.problem {
            case .server(let message):
                notice("exclamationmark.triangle", .Sync.serverSays(message: message)) { retryButton }
            case .unexpectedAnswer:
                notice("exclamationmark.triangle", .Sync.unexpectedAnswer) { retryButton }
            case .storage:
                notice("externaldrive.badge.exclamationmark", .Sync.storageProblem) { retryButton }
            case .noConnection, .sessionExpired, nil:
                EmptyView()
            }
        }
    }

    private var lastLoad: Date? { window.inbox?.lastSync }

    private var retryButton: some View {
        Button(.Sync.tryAgain) { services.sync.sync() }
            .disabled(services.sync.isSyncing)
    }

    private func notice(
        _ systemImage: String, _ text: LocalizedStringResource, @ViewBuilder action: () -> some View
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            // No fixed size here: it would count for the smallest size of the window.
            VStack(alignment: .leading, spacing: 6) {
                Text(plain: text)
                action()
                    .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .overlay(alignment: .bottom) { Divider() }
    }
}
