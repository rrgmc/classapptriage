#if DEBUG
    import Foundation

    /// Stands in for the login items of the system. It changes nothing on this Mac.
    final class InventedLoginItem: LoginItem {
        var state = LoginItemState.off
        /// What macOS does when the app is switched on.
        var stateAfterRegistering: LoginItemState? = .on

        func setOn(_ isOn: Bool) throws {
            guard isOn else { return state = .off }
            guard let stateAfterRegistering else { throw CocoaError(.featureUnsupported) }
            state = stateAfterRegistering
        }

        func openSystemSettings() {}
    }
#endif
