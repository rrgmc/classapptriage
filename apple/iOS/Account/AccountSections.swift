import ClassApp
import SwiftUI
import TriageKit

/// The account in the settings: whose it is, its inboxes, and the button that logs out.
struct AccountSections: View {
    let services: TriageServices
    @Environment(AppModel.self) private var app
    @State private var isLoggingOut = false

    var body: some View {
        if let account = services.account.account {
            Section {
                // It comes with the first sync.
                if !account.fullname.isEmpty { LabeledContent(.Account.paneName, value: account.fullname) }
                LabeledContent(.Account.login, value: account.login)
                LabeledContent(.Account.paneState) {
                    Text(services.account.state == .signedIn ? .Account.stateSignedIn : .Account.stateExpired)
                }
            }
            Section(.Account.paneInboxes) {
                ForEach(services.library.inboxes) { inbox in
                    LabeledContent(inbox.inbox.fullname, value: inbox.inbox.organization?.fullname ?? "")
                }
            }
        }
        Section {
            if let exitDemo = app.exitDemo {
                Button(.Demo.exit, action: exitDemo)
            } else {
                Button(.Account.menuLogOut, role: .destructive) { isLoggingOut = true }
                    .modifier(LogOutQuestion(services: services, isPresented: $isLoggingOut))
            }
        } footer: {
            Text(app.exitDemo == nil ? .Account.paneFooter : .Demo.note)
        }
    }
}
