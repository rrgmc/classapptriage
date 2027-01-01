import ClassApp
import SwiftUI
import TriageKit

/// Asks for the login and the password and, when the server wants one, for a one-time code.
struct SignInView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    /// Whether it renews an expired session, in a sheet.
    var isRenewing = false

    @State private var login = ""
    @State private var password = ""
    @State private var code = ""
    @FocusState private var focus: Field?

    private enum Field { case login, password, code }

    private var account: AccountSession { app.services.account }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(isRenewing ? .Account.renewTitle : .App.appName)
                    .font(isRenewing ? .headline : .largeTitle.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(plain: explanation)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .needsCode = account.state { codeForm } else { passwordForm }
            Text(.App.unofficial)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let startDemo { DemoLink(start: startDemo) }
        }
        .frame(width: 340)
        .padding(isRenewing ? 24 : 40)
        .frame(maxWidth: isRenewing ? nil : .infinity, maxHeight: isRenewing ? nil : .infinity)
        .disabled(account.isWorking)
        .onAppear {
            login = app.services.settings.lastLogin
            focus = login.isEmpty ? .login : .password
        }
        .onChange(of: account.state) { _, state in
            if case .needsCode = state { focus = .code } else { focus = .password }
            // The password is not kept longer than it is needed.
            password = ""
            code = ""
        }
        .onChange(of: login) { account.dismissProblem() }
        .onChange(of: password) { _, new in if !new.isEmpty { account.dismissProblem() } }
        .onChange(of: code) { _, new in if !new.isEmpty { account.dismissProblem() } }
        .onChange(of: account.problem) { _, problem in announce(problem) }
        .alert(Text(.Account.replaceTitle), isPresented: isAskingToReplace, presenting: account.replacement) { _ in
            Button(.Account.replaceConfirm, role: .destructive) { Task { await account.answerReplacement(true) } }
            Button(.Account.cancel, role: .cancel) { Task { await account.answerReplacement(false) } }
        } message: { replacement in
            Text(plain: .Account.replaceMessage(count: replacement.waitingChanges))
        }
    }

    /// Nil while a real session or a one-time code waits.
    private var startDemo: (() -> Void)? {
        isRenewing || account.state != .signedOut ? nil : app.startDemo
    }

    private var explanation: LocalizedStringResource {
        if case .needsCode(let contact, _) = account.state {
            return account.didResendCode ? .Account.codeResent(address: contact.address) : .Account.codeSent(address: contact.address)
        }
        return isRenewing ? .Account.renewExplanation : .Account.explanation
    }

    private var isAskingToReplace: Binding<Bool> {
        Binding { account.replacement != nil } set: { _ in }
    }

    // MARK: - Password

    private var passwordForm: some View {
        VStack(spacing: 16) {
            Form {
                TextField(text: $login) { Text(.Account.login) }
                    .textContentType(.username)
                    .focused($focus, equals: .login)
                SecureField(text: $password) { Text(.Account.password) }
                    .textContentType(.password)
                    .focused($focus, equals: .password)
            }
            .textFieldStyle(.roundedBorder)
            .onSubmit(signIn)
            problem
            buttons {
                Button(.Account.signIn, action: signIn)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSignIn)
            }
        }
    }

    private var canSignIn: Bool { !login.allSatisfy(\.isWhitespace) && !password.isEmpty }

    private func signIn() {
        guard canSignIn, !account.isWorking else { return }
        if let startDemo, DemoLogin.matches(login: login, password: password) { return startDemo() }
        Task { await account.signIn(login: login, password: password) }
    }

    // MARK: - Code

    private var codeForm: some View {
        VStack(spacing: 16) {
            Form {
                TextField(text: $code) { Text(.Account.code) }
                    .textContentType(.oneTimeCode)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .code)
            }
            .textFieldStyle(.roundedBorder)
            .onSubmit(submitCode)
            problem
            buttons {
                Button(.Account.verify, action: submitCode)
                    .keyboardShortcut(.defaultAction)
                    .disabled(code.allSatisfy(\.isWhitespace))
            }
            HStack {
                Button(.Account.resendCode) { Task { await account.resendCode() } }
                Button(.Account.otherAccount) { account.startOver() }
            }
            .buttonStyle(.link)
        }
    }

    private func submitCode() {
        guard !code.allSatisfy(\.isWhitespace), !account.isWorking else { return }
        Task { await account.submit(code: code) }
    }

    // MARK: - Shared

    private func buttons(@ViewBuilder _ main: () -> some View) -> some View {
        HStack {
            if isRenewing {
                Button(.Account.cancel, role: .cancel) {
                    account.startOver()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            Spacer()
            if account.isWorking { ProgressView().controlSize(.small) }
            main()
        }
    }

    @ViewBuilder private var problem: some View {
        if let problem = account.problem {
            Label { Text(problem.text) } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func announce(_ problem: SignInProblem?) {
        if let problem { AccessibilityNotification.Announcement(problem.text).post() }
    }
}

extension SignInProblem {
    /// The words of the server are already in the language of the app.
    var text: String {
        switch self {
        case .server(let message): message
        case .noConnection: String(localized: .Account.problemConnection)
        case .unexpectedAnswer: String(localized: .Account.problemServer)
        case .keychain: String(localized: .Account.problemKeychain)
        case .storage: String(localized: .Account.problemStorage)
        }
    }
}

/// Renews an expired session over the messages, which stay visible.
struct RenewSessionSheet: View {
    var body: some View { SignInView(isRenewing: true) }
}
