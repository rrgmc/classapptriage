import SwiftUI
import TriageKit

/// Asks before it logs out, because the saved messages are deleted.
struct LogOutQuestion: ViewModifier {
    let services: TriageServices
    @Binding var isPresented: Bool
    @State private var hasProblem = false

    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text(.Account.logOutTitle), isPresented: $isPresented, titleVisibility: .visible) {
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
