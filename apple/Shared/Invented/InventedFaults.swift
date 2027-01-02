#if DEBUG
    import InventedClassApp
    import TriageKit

    extension InventedMode {
        /// Makes the server misbehave as `--then=reject` says, and lets a sync find out.
        static func misbehave(_ services: TriageServices) async {
            var behavior = server.behavior
            switch value(of: "--then") {
            case "offline": behavior.isOffline = true
            case "expired": behavior.isSessionExpired = true
            case "reject": behavior.rejectsChanges = true
            case "faulty": behavior.hasFaultyChanges = true
            default: break
            }
            if behavior != server.behavior {
                server.behavior = behavior
                services.sync.sync()
                await services.sync.waitUntilDone()
            }
            await services.library.reload()
        }
    }
#endif
