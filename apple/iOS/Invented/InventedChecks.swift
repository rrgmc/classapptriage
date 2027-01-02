#if DEBUG
    import Foundation
    import TriageKit

    /// Stands in for the background checks of iOS. It starts one only when it is told to.
    final class InventedCheckScheduler: CheckScheduler {
        /// The date of the request that iOS would have.
        private(set) var requested: Date?
        /// How often the app asked for a check.
        private(set) var requests = 0
        var refresh: BackgroundRefresh
        private var run: (@MainActor (any CheckTime) -> Void)?

        init(refresh: BackgroundRefresh = .on) { self.refresh = refresh }

        func register(_ run: @escaping @MainActor (any CheckTime) -> Void) { self.run = run }

        func requestCheck(after date: Date) {
            requested = date
            requests += 1
        }

        func cancelRequest() { requested = nil }

        /// Does what iOS does when it is time for the requested check.
        @discardableResult
        func startCheck() -> InventedCheckTime {
            let time = InventedCheckTime()
            requested = nil
            run?(time)
            return time
        }
    }

    final class InventedCheckTime: CheckTime {
        var isOver: @MainActor () -> Void = {}
        /// Nil while the check runs.
        private(set) var success: Bool?

        func end(success: Bool) { self.success = success }
    }

    /// Runs a background check by hand.
    enum InventedChecks {
        /// Leaves the app without a change on the screen, checks, and comes back.
        static func run(_ app: AppModel) async {
            guard let scheduler = app.backgroundChecks?.scheduler as? InventedCheckScheduler else { return }
            app.personLeft()
            let time = scheduler.startCheck()
            while time.success == nil { try? await Task.sleep(for: .milliseconds(20)) }
            app.personCame()
            if let center = app.notifications.center as? InventedNotificationCenter {
                print("--check: success \(time.success == true), notified \(center.posted.count), badge \(center.badge)")
            }
        }
    }

    extension InventedChecks {
        /// Does what a tap on the notification of a message does, also of one that is gone.
        static func tapNotification(_ id: Int, in app: AppModel) async {
            let inboxes = app.services.library.inboxes.map(\.id)
            let keys = inboxes.map { MessageKey(inboxID: $0, messageID: id) }
            guard let key = keys.first(where: { app.services.library.message($0) != nil }) ?? keys.first else { return }
            app.notifications.center.onOpen(key)
            app.services.sync.sync()
            await app.services.sync.waitUntilDone()
            await app.notifications.waitUntilDone()
        }
    }

    extension InventedMode {
        /// What `--refresh=off` or `--refresh=restricted` says about Background App Refresh.
        static var backgroundRefresh: BackgroundRefresh {
            switch value(of: "--refresh") {
            case "off": .off
            case "restricted": .restricted
            default: .on
            }
        }
    }
#endif
