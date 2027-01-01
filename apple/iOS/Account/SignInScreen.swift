import ClassApp
import SwiftUI
import TriageKit

/// Asks for the login and the password and, when the server wants one, for a one-time code.
struct SignInScreen: View {
    /// Whether it renews an expired session, in a sheet.
    var isRenewing = false

    @Environment(AppModel.self) private var app
    @State private var login = ""
    @State private var password = ""
    @State private var code = ""
    @FocusState private var focus: Field?

    private enum Field { case login, password, code }

    private var account: AccountSession { app.services.account }

    private var needsCode: Bool {
        if case .needsCode = account.state { true } else { false }
    }

    var body: some View {
        Form {
            header
            if needsCode { codeFields } else { passwordFields }
            if let problem = account.problem { problemSection(problem) }
            button
            footer
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(account.isWorking)
        .onAppear {
            login = app.services.settings.lastLogin
            // The first time, the keyboard would hide the explanation and the way into the demo.
            if isRenewing { focus = login.isEmpty ? .login : .password }
        }
        .onChange(of: account.state) {
            focus = needsCode ? .code : .password
            // The password is not kept longer than it is needed.
            password = ""
            code = ""
        }
        .onChange(of: login) { account.dismissProblem() }
        .onChange(of: password) { _, new in if !new.isEmpty { account.dismissProblem() } }
        .onChange(of: code) { _, new in if !new.isEmpty { account.dismissProblem() } }
        .onChange(of: account.problem) { _, problem in
            if let problem { AccessibilityNotification.Announcement(problem.text).post() }
        }
        .modifier(ReplaceAccountQuestion(account: account))
    }

    // MARK: - Texts

    private var header: some View {
        Section {
            VStack(spacing: 8) {
                Text(isRenewing ? .Account.renewTitle : .App.appName)
                    .font(isRenewing ? .title2.bold() : .largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(plain: account.signInExplanation(isRenewing: isRenewing))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, isRenewing ? 0 : 32)
        }
        .listRowBackground(Color.clear)
    }

    private func problemSection(_ problem: SignInProblem) -> some View {
        Section {
            Label { Text(verbatim: problem.text) } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
    }

    private var footer: some View {
        Section {
            VStack(spacing: 20) {
                Text(.App.unofficial).multilineTextAlignment(.center)
                if let startDemo { DemoLink(start: startDemo) }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
    }

    // MARK: - Password

    private var passwordFields: some View {
        Section {
            TextField(text: $login) { Text(.Account.login) }
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .login)
                .submitLabel(.next)
                .onSubmit { focus = .password }
            SecureField(text: $password) { Text(.Account.password) }
                .textContentType(.password)
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit(signIn)
        }
    }

    private var canSignIn: Bool { !login.allSatisfy(\.isWhitespace) && !password.isEmpty }

    private func signIn() {
        guard canSignIn, !account.isWorking else { return }
        if let startDemo, DemoLogin.matches(login: login, password: password) { return startDemo() }
        focus = nil
        Task { await account.signIn(login: login, password: password) }
    }

    /// Nil while a real session or a one-time code waits.
    private var startDemo: (() -> Void)? {
        isRenewing || account.state != .signedOut ? nil : app.startDemo
    }

    // MARK: - Code

    private var codeFields: some View {
        Section {
            // A code can have letters.
            TextField(text: $code) { Text(.Account.code) }
                .textContentType(.oneTimeCode)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .code)
                .submitLabel(.go)
                .onSubmit(submitCode)
            Button(.Account.resendCode) { Task { await account.resendCode() } }
            Button(.Account.otherAccount) { account.startOver() }
        }
    }

    private var canSubmitCode: Bool { !code.allSatisfy(\.isWhitespace) }

    private func submitCode() {
        guard canSubmitCode, !account.isWorking else { return }
        Task { await account.submit(code: code) }
    }

    // MARK: - Button

    private var button: some View {
        Section {
            Button {
                if needsCode { submitCode() } else { signIn() }
            } label: {
                // The size stays the same while it works.
                Text(needsCode ? .Account.verify : .Account.signIn)
                    .opacity(account.isWorking ? 0 : 1)
                    .overlay { if account.isWorking { ProgressView() } }
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(needsCode ? !canSubmitCode : !canSignIn)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
}

/// Renews an expired session over the messages, which are kept.
struct RenewSessionSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    private var account: AccountSession { app.services.account }

    var body: some View {
        NavigationStack {
            SignInScreen(isRenewing: true)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                }
        }
        .interactiveDismissDisabled(account.isWorking)
        .onChange(of: account.state) { if account.state == .signedIn { dismiss() } }
        // Without the code, the session is still expired.
        .onDisappear { account.startOver() }
    }
}
