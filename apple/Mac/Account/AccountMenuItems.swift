import SwiftUI
import TriageKit

/// The items for the account, in the File menu.
struct AccountMenuItems: View {
    let app: AppModel
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        Button(.Account.menuSignIn) { window?.isSigningIn = true }
            .disabled(window == nil || app.services.account.state != .expired)
        if let exitDemo = app.exitDemo {
            Button(.Demo.exit, action: exitDemo)
        } else {
            Button(.Account.menuLogOut) { window?.isLoggingOut = true }
                .disabled(window == nil)
        }
    }
}
