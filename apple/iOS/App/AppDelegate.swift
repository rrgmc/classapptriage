import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // iOS can also start the app for a background check, without a screen. It wants to know now what to run then.
        AppModel.shared.backgroundChecks?.register()
        AppHost.shared.start()
        return true
    }
}
