import ClassApp
import SwiftUI
import TriageKit

/// The account in the settings.
struct AccountPane: View {
    @Environment(AppModel.self) private var app
    @State private var isLoggingOut = false

    private var services: TriageServices { app.services }

    var body: some View {
        Form {
            if let account = services.account.account {
                Section {
                    LabeledContent(.Account.paneName, value: account.fullname)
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
                Section {
                    HStack {
                        Spacer()
                        if let exitDemo = app.exitDemo {
                            Button(.Demo.exit, action: exitDemo)
                        } else {
                            Button(.Account.menuLogOut) { isLoggingOut = true }
                        }
                    }
                } footer: {
                    Text(app.exitDemo == nil ? .Account.paneFooter : .Demo.note)
                        .foregroundStyle(.secondary)
                }
            } else {
                ContentUnavailableView {
                    Label(.Account.stateSignedOut, systemImage: "person.crop.circle.badge.xmark")
                } description: {
                    Text(.Account.stateSignedOutHelp)
                }
            }
        }
        .formStyle(.grouped)
        .modifier(LogOutQuestion(services: services, isPresented: $isLoggingOut))
    }
}
