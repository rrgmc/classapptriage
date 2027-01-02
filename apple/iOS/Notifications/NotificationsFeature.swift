import TriageKit

extension AppModel {
    /// Shows the message of a tapped notification.
    func show(_ key: MessageKey) { screen.open(key) }
}
