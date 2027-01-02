import ClassApp
import Foundation
import Observation
import TriageKit

extension AppSettings {
    /// Whether new Important messages are notified.
    var notifiesImportant: Bool {
        get { value("notifiesImportant", default: true) }
        set { set(newValue, for: "notifiesImportant") }
    }

    /// Whether the icon of the app shows the number of unread Important messages.
    var showsBadge: Bool {
        get { value("showsBadge", default: true) }
        set { set(newValue, for: "showsBadge") }
    }
}

/// Notifies new Important messages, takes the notifications back when the messages were read or deleted,
/// and keeps the badge on the icon of the app.
@Observable
final class NotificationsModel {
    private(set) var permission = NotificationPermission.undetermined
    /// Whether the system was asked for ``permission`` already.
    private(set) var isPermissionKnown = false

    @ObservationIgnored let center: any NotificationCenterAccess
    /// On the Mac, opens the main window, also after it was closed. An iPhone opens the app by itself.
    @ObservationIgnored var openMainWindow: () -> Void = {}
    @ObservationIgnored private var app: AppModel?
    /// Runs when the message of a clicked notification does not exist anymore.
    @ObservationIgnored var messageIsGone: () -> Void = {}
    /// The steps run one after the other.
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var isAsking = false
    /// The message of a clicked notification, until it is loaded.
    @ObservationIgnored private var messageToOpen: MessageKey?

    /// Whether the app asks for the permission by itself, after the first messages. On an iPhone, a row above the list
    /// offers it instead.
    private static var asksAfterSync: Bool {
        #if os(macOS)
            true
        #else
            false
        #endif
    }

    init(center: (any NotificationCenterAccess)? = nil) { self.center = center ?? Self.defaultCenter() }

    private static func defaultCenter() -> any NotificationCenterAccess {
        #if DEBUG
            if InventedMode.isOn { return InventedNotificationCenter(permission: InventedMode.notificationPermission) }
        #endif
        return SystemNotificationCenter()
    }

    private struct State: Equatable {
        var account: AccountSession.State
        var isLoaded: Bool
        var inboxes: [InboxContents]
        var notifies: Bool
        var showsBadge: Bool
    }

    func start(_ app: AppModel) {
        self.app = app
        center.onOpen = { [weak self] in self?.open($0) }
        center.activate()
        let services = app.services
        services.sync.afterSync { [weak self] report in
            self?.enqueue { await $0.checkNewMessages(wasComplete: report.problem == nil) }
        }
        observers.append(Task { [weak self] in
            let states = observedValues {
                State(
                    account: services.account.state, isLoaded: services.library.isLoaded,
                    inboxes: services.library.inboxes, notifies: services.settings.notifiesImportant,
                    showsBadge: services.settings.showsBadge)
            }
            for await _ in states { self?.enqueue { await $0.update() } }
        })
        observers.append(Task { [weak self] in
            // The person may have changed the permission in the settings of the system.
            for await _ in NotificationCenter.default.notifications(named: SystemNotificationCenter.appBecameActive)
                .map({ _ in })
            {
                await self?.readPermission()
            }
        })
    }

    /// Ends the observation, and takes back what the system shows.
    func stop() {
        for observer in observers { observer.cancel() }
        observers = []
        app = nil
        let last = work
        last?.cancel()
        work = Task { [center] in
            await last?.value
            center.removeAll()
            await center.setBadge(0)
        }
    }

    private func enqueue(_ step: @escaping (NotificationsModel) async -> Void) {
        let last = work
        work = Task { [weak self] in
            await last?.value
            if let self { await step(self) }
        }
    }

    /// Waits for everything that has started.
    func waitUntilDone() async { await work?.value }

    // MARK: - Permission

    func readPermission() async {
        let current = await center.permission()
        if current != permission { permission = current }
        if !isPermissionKnown { isPermissionKnown = true }
    }

    /// Asks for the permission, unless the person has already answered.
    func askForPermission() async {
        await readPermission()
        guard permission == .undetermined, !isAsking else { return }
        isAsking = true
        await center.requestPermission()
        isAsking = false
        await readPermission()
    }

    /// Switches the notifications on or off in the settings.
    func setNotifies(_ isOn: Bool) {
        app?.services.settings.notifiesImportant = isOn
        if isOn { Task { await askForPermission() } }
    }

    // MARK: - Messages

    /// Notifies what a sync stored before it was stopped.
    func notifyStoredMessages() async {
        enqueue { await $0.checkNewMessages(wasComplete: false) }
        await waitUntilDone()
    }

    /// Finds the new messages of a sync. They count as handled also while notifications are off, so that
    /// switching them on does not bring old messages.
    private func checkNewMessages(wasComplete: Bool) async {
        guard let services = app?.services else { return }
        await services.library.reload()
        let inboxes = services.library.inboxes
        if services.settings.notifiesImportant { await readPermission() }
        var isHandled = true
        if services.settings.notifiesImportant, permission == .allowed {
            if let new = try? await services.store.newNotable(from: inboxes) {
                for message in new { await center.post(notice(for: message)) }
            } else {
                isHandled = false
            }
        }
        // Only now. An app that the system stops before this line notifies the messages again, under the same ids,
        // instead of never.
        if isHandled { _ = try? await services.store.takeNewNotable(from: inboxes) }
        await update()
        if Self.asksAfterSync, services.settings.notifiesImportant, permission == .undetermined, wasComplete {
            // The messages are on the screen now, so the person knows what the question is about. The
            // answer can take a while, and nothing waits for it.
            Task { await askForPermission() }
        }
        guard wasComplete, let key = messageToOpen, services.library.message(key) == nil else { return }
        messageToOpen = nil
        messageIsGone()
    }

    private func notice(for message: ListedMessage) -> ImportantNotice {
        let inboxes = app?.services.library.inboxes ?? []
        let inbox = inboxes.first { $0.id == message.key.inboxID }?.inbox.fullname ?? ""
        let sender = message.message.entity?.fullname ?? ""
        let summary = message.message.summary
        return ImportantNotice(
            key: message.key, title: sender.isEmpty ? String(localized: .App.appName) : sender,
            subtitle: inboxes.count > 1 ? inbox : "",
            body: summary.isEmpty ? String(localized: .Messages.noSummary) : summary)
    }

    /// Brings the notifications and the badge in line with the messages.
    private func update() async {
        guard let services = app?.services else { return }
        // Until the stored messages are read, nothing says which notifications are out of date.
        guard services.library.isLoaded else { return }
        if services.account.state == .signedOut || !services.settings.notifiesImportant {
            center.removeAll()
        } else {
            let current = Set(services.library.inboxes.flatMap(\.notable).map { ImportantNotice.id(of: $0.key) })
            let old = await center.shownIDs().subtracting(current)
            if !old.isEmpty { center.remove(old) }
        }
        let unread = services.library.inboxes.reduce(0) { $0 + $1.unreadCount(in: .important) }
        await center.setBadge(services.settings.showsBadge ? unread : 0)
        openWaitingMessage()
    }

    // MARK: - Opening

    private func open(_ key: MessageKey) {
        openMainWindow()
        messageToOpen = key
        openWaitingMessage()
    }

    /// The click may have started the app, and the messages come later.
    private func openWaitingMessage() {
        guard let app, let key = messageToOpen, app.services.library.message(key) != nil else { return }
        // Until the session is read, a message that is not stored could not be loaded.
        guard app.services.account.state != .starting else { return }
        messageToOpen = nil
        app.show(key)
    }
}
