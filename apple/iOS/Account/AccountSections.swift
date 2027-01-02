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
                if !account.fullname.isEmpty {
                    LabeledContent { Text(verbatim: account.fullname) } label: { Text(.Account.paneName) }
                }
                LabeledContent { Text(verbatim: account.login) } label: { Text(.Account.login) }
                LabeledContent {
                    Text(services.account.state == .signedIn ? .Account.stateSignedIn : .Account.stateExpired)
                } label: {
                    Text(.Account.paneState)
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
