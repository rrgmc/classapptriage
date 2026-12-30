import SwiftUI
import TriageKit

/// What is known about the messages and the changes.
enum SyncState: Equatable {
    case upToDate
    case noConnection
    case sessionExpired
    /// The last sync had another problem.
    case failed

    init(_ services: TriageServices) {
        let sync = services.sync
        if services.account.state != .signedIn {
            self = .sessionExpired
        } else if !sync.isOnline || sync.problem == .noConnection || services.changes.problem == .noConnection {
            self = .noConnection
        } else {
            self = sync.problem == nil ? .upToDate : .failed
        }
    }

    /// The first line in the sidebar. Without one, the time of the last sync says enough.
    var title: LocalizedStringResource? {
        switch self {
        case .upToDate: nil
        case .noConnection: .Sync.stateOffline
        case .sessionExpired: .Sync.stateExpired
        case .failed: .Sync.stateFailed
        }
    }
}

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

/// Says above the list why the messages may be old, what happens to the changes, and what can be done.
/// It never blocks the window.
struct SyncNotice: View {
    let window: MainWindowModel
    private var services: TriageServices { window.services }

    var body: some View {
        ActionsNotice(window: window)
        let waiting = services.library.waitingChanges
        switch SyncState(services) {
        case .sessionExpired:
            NoticeRow(
                systemImage: "person.crop.circle.badge.exclamationmark", text: .Sync.sessionExpired,
                detail: waiting > 0 ? .Sync.sentAfterSignIn(count: waiting) : nil
            ) {
                Button(.Sync.signIn) { window.isSigningIn = true }
            }
        case .noConnection:
            NoticeRow(
                systemImage: "wifi.slash", text: window.inbox?.lastSync == nil ? .Sync.offlineEmpty : .Sync.offline,
                detail: waiting > 0 ? .Sync.sentWhenOnline(count: waiting) : nil
            ) { retryButton }
        case .failed:
            switch services.sync.problem {
            case .server(let message):
                NoticeRow(systemImage: "exclamationmark.triangle", text: .Sync.serverSays(message: message)) {
                    retryButton
                }
            case .storage:
                NoticeRow(systemImage: "externaldrive.badge.exclamationmark", text: .Sync.storageProblem) {
                    retryButton
                }
            default:
                NoticeRow(systemImage: "exclamationmark.triangle", text: .Sync.unexpectedAnswer) { retryButton }
            }
        case .upToDate:
            // The messages could be loaded, but the changes could not be sent.
            if waiting > 0, services.changes.problem != nil {
                NoticeRow(systemImage: "exclamationmark.triangle", text: .Sync.changesFailed(count: waiting)) {
                    retryButton
                }
            }
        }
    }

    private var retryButton: some View {
        Button(.Sync.tryAgain) { services.sync.sync() }
            .disabled(services.sync.isSyncing)
    }
}

/// A notice above the list, with what the person can do about it.
struct NoticeRow<Action: View>: View {
    let systemImage: String
    let text: LocalizedStringResource
    var detail: LocalizedStringResource?
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            // No fixed size here: it would count for the smallest size of the window.
            VStack(alignment: .leading, spacing: 6) {
                Text(plain: text)
                if let detail { Text(plain: detail).foregroundStyle(.secondary) }
                action.controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .overlay(alignment: .bottom) { Divider() }
        .onAppear { AccessibilityNotification.Announcement(String(localized: text)).post() }
    }
}
