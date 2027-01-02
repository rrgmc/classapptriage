import ClassApp
import SwiftUI
import TriageKit

extension AccountSession {
    /// What the sign-in says below its title.
    func signInExplanation(isRenewing: Bool) -> LocalizedStringResource {
        if case .needsCode(let contact, _) = state {
            return didResendCode ? .Account.codeResent(address: contact.address) : .Account.codeSent(address: contact.address)
        }
        return isRenewing ? .Account.renewExplanation : .Account.explanation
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

/// Asks before another account replaces the stored one, when changes of that one were not sent yet.
struct ReplaceAccountQuestion: ViewModifier {
    let account: AccountSession

    func body(content: Content) -> some View {
        content.alert(Text(.Account.replaceTitle), isPresented: isPresented, presenting: account.replacement) { _ in
            Button(.Account.replaceConfirm, role: .destructive) { Task { await account.answerReplacement(true) } }
            Button(.Account.cancel, role: .cancel) { Task { await account.answerReplacement(false) } }
        } message: { replacement in
            Text(plain: .Account.replaceMessage(count: replacement.waitingChanges))
        }
    }

    private var isPresented: Binding<Bool> {
        Binding { account.replacement != nil } set: { _ in }
    }
}
