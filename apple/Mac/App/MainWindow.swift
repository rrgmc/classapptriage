import QuickLook
import SwiftUI
import TriageKit

struct MainWindow: View {
    @Bindable var window: MainWindowModel
    @Environment(AppModel.self) private var app
    private var account: AccountSession { window.services.account }

    var body: some View {
        Group {
            switch account.state {
            case .starting:
                Color.clear
            case let state where state.showsMessages:
                VStack(spacing: 0) {
                    MailView(window: window, preview: window.preview)
                    if let exitDemo = app.exitDemo { DemoBar(exit: exitDemo) }
                }
            default:
                SignInView()
                    .navigationTitle(Text(.App.appName))
            }
        }
        .frame(minWidth: account.state.showsMessages ? 760 : 480, minHeight: 420)
        .modifier(LogOutQuestion(services: window.services, isPresented: $window.isLoggingOut))
        .modifier(UpdateNotice(window: window))
    }
}

/// The three columns.
private struct MailView: View {
    @Bindable var window: MainWindowModel
    @Bindable var preview: FilePreview
    private var library: MailLibrary { window.services.library }

    var body: some View {
        NavigationSplitView {
            Sidebar(window: window)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 320)
        } content: {
            Group {
                if window.mailbox?.kind == .moments {
                    MomentsList(window: window)
                } else {
                    MessageList(window: window)
                }
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 340, max: 560)
        } detail: {
            Group {
                if window.mailbox?.kind == .moments {
                    MomentReader(window: window)
                } else {
                    Reader(window: window)
                }
            }
            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar(id: "main") { MainToolbar(window: window) }
        .focusedSceneValue(\.mainWindow, window)
        .quickLookPreview($preview.shown, in: preview.urls)
        .sheet(isPresented: $window.isSigningIn) { RenewSessionSheet() }
        .modifier(NewRuleSheet(window: window))
        .onChange(of: library.inboxes, initial: true) { window.followLibrary() }
        .onChange(of: library.isLoaded) { window.followLibrary() }
        .onChange(of: window.services.account.state) { _, state in
            if state == .signedIn { window.isSigningIn = false }
        }
    }
}
