import SwiftUI
import TriageKit

/// Says at the bottom of the sidebar whether the messages are up to date, and whether changes wait.
struct SyncStatus: View {
    let window: MainWindowModel
    private var services: TriageServices { window.services }

    /// The oldest of the inboxes, so that it never promises too much.
    private var lastSync: Date? {
        let dates = services.library.inboxes.map(\.lastSync)
        return dates.contains(nil) ? nil : dates.compactMap(\.self).min()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let progress = services.sync.progress {
                switch progress {
                case .messages:
                    ProgressView { Text(.Sync.checking) }
                case .contents(let done, let count):
                    ProgressView(value: Double(done), total: Double(count)) { Text(.Sync.loadingContents) }
                }
            } else {
                state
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

    @ViewBuilder private var state: some View {
        let state = SyncState(services)
        let waiting = services.library.waitingChanges
        VStack(alignment: .leading, spacing: 2) {
            if let title = state.title { Text(title).fontWeight(.medium) }
            // Without a problem, a change only waits for a moment, or for the end of its hold.
            if waiting > 0, state != .upToDate || services.changes.problem != nil {
                Text(.Sync.changesWaiting(count: waiting))
            }
            if let lastSync {
                TimelineView(.everyMinute) { context in
                    LastSyncText(date: lastSync, now: context.date, isCurrent: state == .upToDate)
                }
                .help(lastSync.formatted(date: .complete, time: .shortened))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Updated" promises that nothing newer is known. With a problem, it only names the last time.
private struct LastSyncText: View {
    let date: Date
    let now: Date
    let isCurrent: Bool

    var body: some View {
        if now.timeIntervalSince(date) < 60 {
            Text(isCurrent ? .Sync.updatedNow : .Sync.lastUpdatedNow)
        } else {
            let time = date.formatted(.relative(presentation: .named))
            Text(isCurrent ? .Sync.updated(time: time) : .Sync.lastUpdated(time: time))
        }
    }
}
