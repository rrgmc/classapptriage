import SwiftUI

// The place for the notifications and the Dock badge of milestone M3. The model is already started with
// the app. The settings pane goes into `SettingsWindow`.

@Observable
final class NotificationsModel {
    /// Use `app.services.sync.afterSync` to learn about new messages, and `app.window.open` to show one.
    func start(_ app: AppModel) {}
}
