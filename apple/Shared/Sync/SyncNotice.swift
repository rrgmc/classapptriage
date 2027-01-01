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

/// Says above the list why the messages may be old, what happens to the changes, and what can be done.
/// It never blocks the window. Each app has its own `NoticeRow`.
struct SyncNotice: View {
    let services: TriageServices
    /// The inbox of the list.
    let inbox: InboxContents?
    /// Asks for the password again.
    let signIn: () -> Void

    var body: some View {
        let waiting = services.library.waitingChanges
        switch SyncState(services) {
        case .sessionExpired:
            NoticeRow(
                systemImage: "person.crop.circle.badge.exclamationmark", text: .Sync.sessionExpired,
                detail: waiting > 0 ? .Sync.sentAfterSignIn(count: waiting) : nil
            ) {
                Button(.Sync.signIn, action: signIn)
            }
        case .noConnection:
            NoticeRow(
                systemImage: "wifi.slash", text: inbox?.lastSync == nil ? .Sync.offlineEmpty : .Sync.offline,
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
