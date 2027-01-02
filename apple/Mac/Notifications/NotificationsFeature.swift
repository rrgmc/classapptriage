import AppKit
import SwiftUI
import TriageKit

extension AppModel {
    /// Shows the message of a clicked notification.
    func show(_ key: MessageKey) { window.open(key) }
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
