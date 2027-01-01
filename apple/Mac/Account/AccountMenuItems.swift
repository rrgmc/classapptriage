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

/// Asks before it logs out, because the saved messages are deleted.
struct LogOutQuestion: ViewModifier {
    let services: TriageServices
    @Binding var isPresented: Bool
    @State private var hasProblem = false

    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text(.Account.logOutTitle), isPresented: $isPresented) {
                Button(.Account.logOut, role: .destructive, action: logOut)
                Button(.Account.cancel, role: .cancel) {}
            } message: {
                let waiting = services.library.waitingChanges
                Text(waiting == 0 ? .Account.logOutMessage : .Account.logOutMessageWaiting(count: waiting))
            }
            .alert(Text(.Account.logOutProblem), isPresented: $hasProblem) {}
    }

    private func logOut() {
        Task {
            do { try await services.signOut() } catch { hasProblem = true }
        }
    }
}
