#if DEBUG
    import TriageKit

    #if os(macOS)
        import AppKit
    #endif

    /// Stands in for the notifications of the system. It asks for no permission and shows only the badge
    /// in the Dock.
    final class InventedNotificationCenter: NotificationCenterAccess {
        var onOpen: (MessageKey) -> Void = { _ in }
        var currentPermission: NotificationPermission
        /// What the person answers when the app asks.
        var answer = NotificationPermission.allowed
        private(set) var requests = 0
        /// Every notification that was posted, also those that are gone.
        private(set) var posted: [ImportantNotice] = []
        private(set) var shown: [ImportantNotice] = []
        private(set) var badge = 0

        init(permission: NotificationPermission = .undetermined) { currentPermission = permission }

        func activate() {}
        func permission() async -> NotificationPermission { currentPermission }

        func requestPermission() async {
            requests += 1
            if currentPermission == .undetermined { currentPermission = answer }
        }

        func post(_ notice: ImportantNotice) async {
            posted.append(notice)
            shown.append(notice)
        }

        func shownIDs() async -> Set<String> { Set(shown.map(\.id)) }
        func remove(_ ids: Set<String>) { shown.removeAll { ids.contains($0.id) } }
        func removeAll() { shown = [] }

        func setBadge(_ count: Int) async {
            badge = count
            #if os(macOS)
                if !InventedMode.isTesting { NSApp.dockTile.badgeLabel = count == 0 ? nil : count.formatted() }
            #endif
        }
    }

    extension InventedMode {
        /// The permission that `--notifications=denied` or `--notifications=undetermined` names.
        static var notificationPermission: NotificationPermission {
            switch value(of: "--notifications") {
            case "denied": .denied
            case "undetermined": .undetermined
            default: isTesting ? .undetermined : .allowed
            }
        }
    }
#endif
