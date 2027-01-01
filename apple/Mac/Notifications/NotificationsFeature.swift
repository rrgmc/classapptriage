import AppKit
import ClassApp
import SwiftUI
import TriageKit

extension AppSettings {
    /// Whether new Important messages are notified.
    var notifiesImportant: Bool {
        get { value("notifiesImportant", default: true) }
        set { set(newValue, for: "notifiesImportant") }
    }

    /// Whether the Dock shows the number of unread Important messages.
    var showsBadge: Bool {
        get { value("showsBadge", default: true) }
        set { set(newValue, for: "showsBadge") }
    }
}

/// Notifies new Important messages, takes the notifications back when the messages were read or deleted,
/// and keeps the badge in the Dock.
@Observable
final class NotificationsModel {
    private(set) var permission = NotificationPermission.undetermined

    @ObservationIgnored let center: any NotificationCenterAccess
    /// Opens the main window, also after it was closed.
    @ObservationIgnored var openMainWindow: () -> Void = {}
    @ObservationIgnored private var app: AppModel?
    /// The steps run one after the other.
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var isAsking = false
    /// The message of a clicked notification, until it is loaded.
    @ObservationIgnored private var messageToOpen: MessageKey?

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
            let states = Observations {
                State(
                    account: services.account.state, isLoaded: services.library.isLoaded,
                    inboxes: services.library.inboxes, notifies: services.settings.notifiesImportant,
                    showsBadge: services.settings.showsBadge)
            }
            for await _ in states { self?.enqueue { await $0.update() } }
        })
        observers.append(Task { [weak self] in
            // The person may have changed the permission in the System Settings.
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification)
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
        work?.cancel()
        app = nil
        center.removeAll()
        center.setBadge(0)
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

    /// Finds the new messages of a sync. They count as handled also while notifications are off, so that
    /// switching them on does not bring old messages.
    private func checkNewMessages(wasComplete: Bool) async {
        guard let services = app?.services else { return }
        await services.library.reload()
        let new = (try? await services.store.takeNewNotable(from: services.library.inboxes)) ?? []
        if services.settings.notifiesImportant {
            await readPermission()
            if permission == .allowed {
                for message in new { await center.post(notice(for: message)) }
            } else if permission == .undetermined, wasComplete {
                // The messages are on the screen now, so the person knows what the question is about. The
                // answer can take a while, and nothing waits for it.
                Task { await askForPermission() }
            }
        }
        if wasComplete { messageToOpen = messageToOpen.flatMap { services.library.message($0) == nil ? nil : $0 } }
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
        center.setBadge(services.settings.showsBadge ? unread : 0)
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
        messageToOpen = nil
        app.window.open(key)
    }
}

extension NotificationsModel {
    /// Takes the action that opens a window. Only a part of the interface can have it.
    func openMainWindow(with openWindow: OpenWindowAction) {
        openMainWindow = {
            // Tests and pictures run in the background and stay there.
            if NSApp.activationPolicy() == .regular { NSApp.activate() }
            openWindow(id: AppModel.mainWindowID)
            NSApp.windows.first { $0.isMiniaturized && $0.identifier?.rawValue == AppModel.mainWindowID }?.deminiaturize(nil)
        }
    }
}
