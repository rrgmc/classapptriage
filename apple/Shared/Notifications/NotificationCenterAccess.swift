import TriageKit
import UserNotifications

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// Whether the system lets the app notify.
enum NotificationPermission: Hashable {
    /// The person was not asked yet.
    case undetermined
    case denied
    case allowed
}

/// What one notification shows.
struct ImportantNotice: Hashable, Identifiable {
    var key: MessageKey
    var title: String
    /// The inbox, when the account has several.
    var subtitle: String
    var body: String

    var id: String { Self.id(of: key) }

    static func id(of key: MessageKey) -> String { "message:\(key.inboxID):\(key.messageID)" }

    /// The message that a notification is about.
    static func key(of id: String) -> MessageKey? {
        let parts = id.split(separator: ":")
        guard parts.count == 3, parts[0] == "message", let inbox = Int(parts[1]), let message = Int(parts[2]) else {
            return nil
        }
        return MessageKey(inboxID: inbox, messageID: message)
    }
}

/// The notifications of the system and the badge on the icon of the app. Tests and invented data use another one,
/// which asks for no permission and shows nothing.
protocol NotificationCenterAccess: AnyObject {
    /// Runs when the person clicks or taps a notification.
    var onOpen: (MessageKey) -> Void { get set }

    /// Call it before the launch has finished, so that a click or tap that started the app arrives.
    func activate()
    func permission() async -> NotificationPermission
    /// Asks the person, unless they have already answered.
    func requestPermission() async
    func post(_ notice: ImportantNotice) async
    /// The ids of the notifications that are still shown.
    func shownIDs() async -> Set<String>
    func remove(_ ids: Set<String>)
    func removeAll()
    /// Zero removes the badge.
    func setBadge(_ count: Int) async
}

final class SystemNotificationCenter: NSObject, NotificationCenterAccess {
    var onOpen: (MessageKey) -> Void = { _ in }
    private var center: UNUserNotificationCenter { .current() }

    func activate() { center.delegate = self }

    func permission() async -> NotificationPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .undetermined
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async { _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound]) }

    func post(_ notice: ImportantNotice) async {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.subtitle = notice.subtitle
        content.body = notice.body
        content.sound = .default
        content.threadIdentifier = "inbox:\(notice.key.inboxID)"
        try? await center.add(UNNotificationRequest(identifier: notice.id, content: content, trigger: nil))
    }

    func shownIDs() async -> Set<String> { Set(await center.deliveredNotifications().map(\.request.identifier)) }

    func remove(_ ids: Set<String>) { center.removeDeliveredNotifications(withIdentifiers: Array(ids)) }

    func removeAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    func setBadge(_ count: Int) async {
        #if os(macOS)
            NSApp.dockTile.badgeLabel = count == 0 ? nil : count.formatted()
        #else
            try? await center.setBadgeCount(count)
        #endif
    }

    /// The notification of the app that the person has come to it.
    static var appBecameActive: Notification.Name {
        #if os(macOS)
            NSApplication.didBecomeActiveNotification
        #else
            UIApplication.didBecomeActiveNotification
        #endif
    }
}

extension SystemNotificationCenter: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = response.notification.request.identifier
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in
                if let key = ImportantNotice.key(of: id) { onOpen(key) }
            }
        }
        completionHandler()
    }

    /// Runs while the app is in front. The message is then already in the list, so no banner covers it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler(.list)
    }
}
